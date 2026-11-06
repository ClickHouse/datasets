# CourtListener: the full text of American case law, and the citation graph that joins it up.
#
# https://www.courtlistener.com/help/api/bulk-data/ - Public Domain Mark. Opinions of US
# courts are not copyrightable, and the Free Law Project marks the bulk files accordingly.
#
# A quarterly snapshot in a public, listable S3 bucket: 61 GB of bz2, of which 55 GB is the
# opinions and their text. Six tables here out of the twenty-odd they publish; the rest is
# financial disclosures, oral argument audio metadata and the judge database, which are
# interesting but are not what makes this dataset worth having.
#
# Two things about the files shape the loader.
#
# They are PostgreSQL `COPY TO ... WITH (FORMAT csv, ESCAPE '\')`, and that escape is not
# standard CSV: an embedded quote is backslashed, not doubled, so any ordinary CSV reader -
# ClickHouse's included - ends the field early and puts the rest of the row in the wrong
# columns. pgcsv2tsv reads the Postgres dialect and writes TSV. It was checked field for
# field against Python's csv module with the same dialect over 343,046 fields of the
# opinions table and 67,220 of the courts table, with no disagreement.
#
# And they are bzip2, which single-threaded decompresses at 7.7 MB/s here - two hours for the
# opinions file on its own. lbzip2 does the same bytes in six minutes across 32 cores, and
# was verified to produce identical output on the complete files.

CL_BUCKET="${CL_BUCKET:-https://com-courtlistener-storage.s3.amazonaws.com}"

# Which bulk file feeds which table. Order matters only in that the small ones go first, so a
# failure in the 55 GB one does not leave the collection with a citation graph and no courts.
courtlistener_tables() {
    cat <<'LIST'
courts                  courtlistener_courts
citations               courtlistener_citations
clusters                courtlistener_clusters
dockets                 courtlistener_dockets
citation-map            courtlistener_citation_map
opinions                courtlistener_opinions
LIST
}

# The bulk file name differs from the table name for two of them.
courtlistener_file() {
    case "$1" in
        clusters) echo "opinion-clusters" ;;
        *)        echo "$1" ;;
    esac
}

# CSV columns never loaded. html_with_citations is CourtListener's re-rendering of whichever
# of the seven source columns is set, with hyperlinks inserted: it duplicates the text and
# doubles the bytes through the pipe. local_path is a path on their disk.
courtlistener_drop() {
    case "$1" in
        opinions) echo "html_with_citations local_path" ;;
        *)        echo "" ;;
    esac
}

# courtlistener_snapshot -> the most recent snapshot date in the bucket, as YYYY-MM-DD.
#
# Taken from the courts file, which is the smallest and is written in the same run as the
# others, so if it is there the snapshot is complete.
courtlistener_snapshot() {
    curl -fsS --max-time 120 "$CL_BUCKET/?list-type=2&prefix=bulk-data/courts-" \
        | grep -oE 'bulk-data/courts-[0-9]{4}-[0-9]{2}-[0-9]{2}\.csv\.bz2' \
        | grep -oE '[0-9]{4}-[0-9]{2}-[0-9]{2}' | sort | tail -1
}

courtlistener_build() {
    local bin="$WORK_DIR/pgcsv2tsv" src="$DATASET_DIR/pgcsv2tsv.c"
    if [ ! -x "$bin" ] || [ "$src" -nt "$bin" ]; then
        mkdir -p "$WORK_DIR"
        gcc -O2 -o "$bin" "$src" || die "could not compile pgcsv2tsv"
        log "compiled pgcsv2tsv"
    fi
    echo "$bin"
}

# courtlistener_one <short name> <table> <snapshot date>
courtlistener_one() {
    local short="$1" table="$2" snap="$3"
    local file url bz2 bin hdr idx struct sel stage n drop
    file="$(courtlistener_file "$short")"
    url="$CL_BUCKET/bulk-data/$file-$snap.csv.bz2"
    bz2="$WORK_DIR/$file.csv.bz2"
    bin="$(courtlistener_build)"
    sel="$DATASET_DIR/select/$table.sql"
    [ -f "$sel" ] || die "$table: no select in select/"

    fetch "$url" "$bz2"
    [ -s "$bz2" ] || die "$short: nothing downloaded"

    # The column list is read from the file rather than written down here, so a column that
    # upstream renames or removes fails the load loudly instead of shifting everything after
    # it by one. Dropped columns are removed from both the indices and the structure.
    # The `|| true` is not cosmetic: head closes the pipe after one line, lbzip2 takes
    # SIGPIPE for it, and under pipefail that would end the run with status 141.
    hdr="$( { lbzip2 -dc "$bz2" 2>/dev/null || true; } | head -1 )"
    [ -n "$hdr" ] || die "$short: the file has no header"
    drop="$(courtlistener_drop "$short")"
    read -r idx struct < <(python3 - "$hdr" "$drop" <<'PY'
import sys
cols = sys.argv[1].strip().split(',')
drop = set(sys.argv[2].split())
missing = drop - set(cols)
if missing:
    sys.exit('columns to drop are not in the file: ' + ', '.join(sorted(missing)))
keep = [(i + 1, c) for i, c in enumerate(cols) if c not in drop]
print(','.join(str(i) for i, _ in keep),
      ' '.join('`%s` String' % c for _, c in keep).replace(' `', ', `'))
PY
    ) || die "$short: could not map the columns"

    stage="$(create_staging "$table")"
    log "$table: loading $(du -h "$bz2" | cut -f1) of bz2"
    # lbzip2 for the decompression, pgcsv2tsv for the dialect, clickhouse local for the types.
    # Three processes and no temporary file: the opinions table is 327 GB of CSV unpacked.
    if ! lbzip2 -dc "$bz2" \
         | "$bin" "$idx" \
         | clickhouse local --input-format TSV --structure "$struct" \
             --input_format_null_as_default 1 --max_memory_usage 20000000000 \
             --query "$(cat "$sel") FORMAT Native" \
         | ch --query "INSERT INTO \`$DB\`.\`$stage\` FORMAT Native"; then
        ch_query "DROP TABLE IF EXISTS \`$DB\`.\`$stage\`"
        die "$table: the load failed"
    fi
    n="$(ch_query "SELECT count() FROM \`$DB\`.\`$stage\`")"
    [ "${n:-0}" -gt 0 ] || { ch_query "DROP TABLE IF EXISTS \`$DB\`.\`$stage\`"; die "$table: loaded nothing"; }
    replace_from_staging "$table" "$stage"
    rm -f "$bz2"
    log "$table: $(printf "%'d" "$n") rows"
}

# courtlistener_load - the whole snapshot. Every table is replaced, because CourtListener
# publishes a full dump each quarter and corrects history in it.
#
# CL_ONLY restricts the run to the named short names, space separated. Reloading one table
# after a schema change is otherwise an hour of re-downloading the other five.
courtlistener_load() {
    local snap short table
    snap="${CL_SNAPSHOT:-$(courtlistener_snapshot)}"
    [ -n "$snap" ] || die "could not find a snapshot in the bucket"
    log "snapshot $snap"
    while read -r short table; do
        [ -n "$table" ] || continue
        if [ -n "${CL_ONLY:-}" ]; then
            grep -qw -- "$short" <<<"$CL_ONLY" || continue
        fi
        courtlistener_one "$short" "$table" "$snap"
    done < <(courtlistener_tables)
}

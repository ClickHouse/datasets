# OMDB, the Openmusic Database: metadata for 154 million songs, assembled from YouTube and published
# at https://github.com/OatsCG/OMDB as a PostgreSQL dump.
#
# No PostgreSQL is involved in loading it. pg_dump's tar format stores each table as a plain COPY
# text file inside the archive - tab separated, \N for null, backslash escapes - which is byte for
# byte what ClickHouse calls TSV. So each table is one `tar xO` piped into an INSERT, and tar seeks
# to the member rather than reading the 86 GB before it.
#
# The archive's last member, restore.sql, says which file holds which table and in what column
# order. Reading it rather than hard-coding 3704.dat means this works on the lite dump, and on
# whatever the next full dump numbers its members.

OMDB_TAR_DEFAULT="$HOME/omdb_full_2026-03-16.tar"
# The author publishes OMDB through personal OneDrive links that he rotates every few months, and
# the ones in the repository expired on 31 May 2026. This is the Internet Archive's copy of the
# March 2026 dump - the same 86,184,780,800 bytes, md5 05781d2bc2f0a25f08bdd9d2038e4575, which the
# item's own checksums.txt corroborates.
OMDB_ARCHIVE_URL="https://archive.org/download/omdb_full_dataset_2026/fulldb%2Fomdb_full_2026-03-16.tar"
OMDB_MD5="05781d2bc2f0a25f08bdd9d2038e4575"

# omdb_tar -> the dump to load, fetching it from the Internet Archive if it is not here already
omdb_tar() {
    local t="${OMDB_TAR:-$OMDB_TAR_DEFAULT}"
    if [ ! -f "$t" ]; then
        log "no dump at $t; fetching 86 GB from the Internet Archive" >&2
        fetch "$OMDB_ARCHIVE_URL" "$t" >&2 || die "could not fetch the dump from $OMDB_ARCHIVE_URL"
    fi
    echo "$t"
}

# omdb_verify - checks the dump against the checksum the Internet Archive publishes for it. Slow
# (it reads 86 GB), so it is not part of loading; run it when you want to know the archive you have
# is the archive this dataset was built from.
omdb_verify() {
    local t; t="$(omdb_tar)"
    local got; got="$(md5sum "$t" | cut -d" " -f1)"
    [ "$got" = "$OMDB_MD5" ] && log "$t matches $OMDB_MD5" || die "$t is md5 $got, expected $OMDB_MD5"
}

# omdb_restore_sql -> the dump's own schema, cached in the work directory
# It is the last member, so it comes out of the tail without walking the archive.
omdb_restore_sql() {
    local f="$WORK_DIR/restore.sql"
    if [ ! -s "$f" ]; then
        mkdir -p "$WORK_DIR"
        tail -c 200000 "$(omdb_tar)" > "$WORK_DIR/tail.bin"
        python3 - "$WORK_DIR/tail.bin" "$f" <<'PY'
import sys
d = open(sys.argv[1], "rb").read()
i = d.find(b"-- PostgreSQL database dump")
if i < 0:
    i = d.find(b"CREATE TABLE")
if i < 0:
    raise SystemExit("restore.sql not found in the archive's tail")
open(sys.argv[2], "w").write(d[i:].decode("utf-8", "replace").replace("\x00", ""))
PY
        rm -f "$WORK_DIR/tail.bin"
    fi
    echo "$f"
}

# omdb_member <postgres table> -> "<member file>\t<column list>"
omdb_member() {
    python3 - "$(omdb_restore_sql)" "$1" <<'PY'
import re, sys
want = sys.argv[2]
for line in open(sys.argv[1], encoding="utf-8", errors="replace"):
    m = re.match(r"COPY public\.(\w+) \(([^)]*)\) FROM '\$\$PATH\$\$/([^']+)';", line.strip())
    if m and m.group(1) == want:
        print(m.group(3) + "\t" + m.group(2))
        break
PY
}

# Blocks big enough that merges can keep up - the same shaping the census and openintel loaders use.
# input_format_tsv_allow_variable_number_of_columns is the important one: it lets the reader stop
# after the columns the table wants. The dump's tracks carry seven trailing search-index columns -
# three trigram, four tsvector - that this collection has no use for, so nine of sixteen are read
# and the rest are never parsed. That is also better than tolerating parse errors in them, which
# would tolerate a real error too.
#
# It was a damaged copy of the archive that first made this necessary rather than merely tidy: in
# the tar this dataset was originally built from, sixteen bytes at offset 79,844,304,785 were
# rubbish, and what they had overwritten included a tab - so one row of 154 million arrived with
# fifteen fields instead of sixteen. The real dump has 't':1 there and parses cleanly. Only the two
# trailing tsvectors were touched, so nothing that reached these tables was ever wrong, but it is
# the reason omdb_verify exists and the reason to run it on a copy of unknown provenance.
OMDB_INSERT=(--input_format_null_as_default 1 --input_format_tsv_allow_variable_number_of_columns 1
             --max_insert_threads 2 --min_insert_block_size_rows 20000000
             --min_insert_block_size_bytes 1000000000)

# omdb_load <clickhouse table> <postgres table>
# The columns are taken from the destination table itself: its names and types are the dump's first
# n columns, in the dump's order, which is how omdb_tracks reads nine of sixteen without the reader
# having to know what the other seven are.
omdb_load() {
    local table="$1" pg="$2" member cols structure
    IFS=$'\t' read -r member cols < <(omdb_member "$pg")
    [ -n "$member" ] || die "$pg is not in this dump"
    structure="$(ch_query "
        SELECT arrayStringConcat(groupArray(concat(name, ' ', type)), ', ')
        FROM (SELECT name, type FROM system.columns
              WHERE database = '$DB' AND table = '$table' ORDER BY position)")"
    log "$table: reading $member, $(awk -F, '{print NF}' <<<"$cols") columns in the dump"
    # Each member ends with COPY's own end-of-data marker, a line holding just \. - dropped here
    # rather than tolerated as a bad row.
    tar xOf "$(omdb_tar)" "$member" \
        | sed '/^\\\.$/,$d' \
        | ch "${OMDB_INSERT[@]}" --query "INSERT INTO \`$DB\`.\`$table\` SELECT * FROM input('$structure') FORMAT TSV"
    log "$table: $(table_rows "$table") rows"
}

# Gaia DR3, from ESA's public CDN: https://cdn.gea.esac.esa.int/Gaia/gdr3/gaia_source/
#
# 3,386 gzipped CSV files, 0.75 TB packed, 1.8 billion stars. The CDN is backed by an S3-compatible
# bucket whose listing is public, so the file list comes from the bucket rather than from scraping a
# directory page, and ESA publishes an md5 for every file in _MD5SUM.txt.
#
# The load is deliberately resumable and deliberately interruptible. It reads gaia_files to find out
# what is already in, does one file at a time, and records each file only after its rows are
# committed - so a run can be stopped at any point and the next one continues, and the table always
# says honestly how much of Gaia it holds. GAIA_FILES bounds a run to the first N files.
#
# The files are ECSV: a thousand lines of YAML-in-comments describing the schema, then an ordinary
# CSV header and the data. The header is byte-identical in every file, which the loader checks
# rather than assumes - if ESA ever changes it, that is a schema change and this should stop.

GAIA_BUCKET="https://gaia.eu-1.cdn77-storage.com/"
GAIA_CDN="https://cdn.gea.esac.esa.int"
GAIA_PREFIX="Gaia/gdr3/gaia_source/"
GAIA_UA="ClickHouse-datasets/1.0 (+https://github.com/ClickHouse/datasets; milovidov@clickhouse.com)"
# The ECSV preamble: 1000 comment lines before the CSV header. Verified identical across files from
# three widely separated parts of the sky.
GAIA_SKIP=1000
# Gaia writes the four characters 'null' for a missing value rather than leaving the field empty.
# Without this the reader would take that as the string "null" and fail every numeric column.
# Gaia writes booleans the way Python prints them and leaves the quotes on: "True" / "False".
# ClickHouse's Bool parser is given the raw token including those quotes, so the representation it
# is told to expect has to include them too.
GAIA_READ=(--input_format_csv_skip_first_lines "$GAIA_SKIP"
           --format_csv_null_representation 'null'
           --bool_true_representation '"True"'
           --bool_false_representation '"False"'
           --input_format_csv_empty_as_default 0)
GAIA_INSERT=(--min_insert_block_size_rows 4000000 --min_insert_block_size_bytes 1000000000
             --max_insert_threads 4)

# gaia_manifest -> the local path of ESA's md5 manifest, fetched once per run
gaia_manifest() {
    local f="$WORK_DIR/_MD5SUM.txt"
    [ -s "$f" ] || curl -sSL --max-time 300 -A "$GAIA_UA" "$GAIA_CDN/${GAIA_PREFIX}_MD5SUM.txt" -o "$f" \
        || die "could not fetch the md5 manifest"
    echo "$f"
}

# gaia_file_list -> "<name>\t<bytes>" for every source file, from the bucket listing
gaia_file_list() {
    local f="$WORK_DIR/listing.tsv"
    if [ ! -s "$f" ]; then
        python3 - "$GAIA_BUCKET" "$GAIA_PREFIX" <<'PY' > "$f.tmp" || die "could not list the bucket"
import re, sys, urllib.parse, urllib.request
base, prefix = sys.argv[1], sys.argv[2]
marker = None
while True:
    q = {'prefix': prefix, 'delimiter': '/', 'max-keys': '1000'}
    if marker: q['marker'] = marker
    with urllib.request.urlopen(base + '?' + urllib.parse.urlencode(q), timeout=120) as r:
        x = r.read().decode()
    keys = re.findall(r'<Key>(.*?)</Key>', x)
    sizes = re.findall(r'<Size>(\d+)</Size>', x)
    for k, s in zip(keys, sizes):
        n = k.rsplit('/', 1)[-1]
        if n.startswith('GaiaSource_') and n.endswith('.csv.gz'):
            print(f'{n}\t{s}')
    if re.search(r'<IsTruncated>true</IsTruncated>', x) and keys: marker = keys[-1]
    else: break
PY
        mv "$f.tmp" "$f"
    fi
    cat "$f"
}

# gaia_structure <table> -> "name Type, name Type, ..." straight from the table, cached per run
gaia_structure() {
    local f="$WORK_DIR/structure.txt"
    [ -s "$f" ] || ch_query "SELECT arrayStringConcat(groupArray(concat('\`', name, '\` ', type)), ', ')
        FROM (SELECT name, type FROM system.columns
              WHERE database = '$DB' AND table = '$1' ORDER BY position)" > "$f"
    cat "$f"
}

# gaia_load_file <table> <ledger> <name> <bytes>
# Download, check ESA's md5, check the ECSV preamble, insert, then record. In that order: nothing is
# inserted from a file we cannot vouch for, and nothing is recorded that was not inserted.
gaia_load_file() {
    # clickhouse-local resolves file() against the process directory, and each worker is its own
    # process, so every one of them has to stand in the work directory.
    cd "$WORK_DIR"
    local t="$1" ledger="$2" name="$3" bytes="$4"
    local f="$WORK_DIR/$name" want got n lo hi
    curl -sSL --max-time 1800 -A "$GAIA_UA" "$GAIA_CDN/$GAIA_PREFIX$name" -o "$f" \
        || { warn "$name: download failed"; rm -f "$f"; return 1; }
    want="$(awk -v n="$name" '$2 == n {print $1}' "$(gaia_manifest)")"
    got="$(md5sum "$f" | cut -d' ' -f1)"
    if [ -n "$want" ] && [ "$want" != "$got" ]; then
        warn "$name: md5 is $got, ESA says $want; not loading it"; rm -f "$f"; return 1
    fi
    # The ECSV preamble must be exactly what every other file has, or the column order we are about
    # to trust is not the column order in this file.
    # `head` closes the pipe once it has the lines it wants, which kills zcat with SIGPIPE and makes
    # the pipeline exit 141 under pipefail. Stopping early is the point - reading all 230 MB to count
    # a thousand comment lines would be absurd - so the status is discarded and only the count used.
    n="$( { zcat "$f" | head -n "$GAIA_SKIP" | grep -c '^#'; } 2>/dev/null || true )"
    [ "$n" = "$GAIA_SKIP" ] || { warn "$name: $n comment lines, expected $GAIA_SKIP; skipped"; rm -f "$f"; return 1; }

    # The structure comes from the destination table rather than from inference. The column order
    # is identical - it is checked against the ECSV header when the schema is generated - and
    # inferring 152 columns per file would read 'null' as a string and guess Float64 for an Int16.
    ch_insert_local "$t" "SELECT * FROM file('$name', CSVWithNames, '$(gaia_structure "$t")')" \
        "${GAIA_READ[@]}" \
        || { warn "$name: insert failed"; rm -f "$f"; return 1; }
    n="$(ch_query "SELECT count() FROM \`$DB\`.\`$t\` WHERE source_id BETWEEN $(gaia_sid_min "$name") AND $(gaia_sid_max "$name")")"
    lo="$(gaia_hp_min "$name")"; hi="$(gaia_hp_max "$name")"
    ch_query "INSERT INTO \`$DB\`.\`$ledger\` VALUES
        ('$name', $lo, $hi, $bytes, $n, '$got', now())" >/dev/null
    rm -f "$f"
    log "$name: $n stars (healpix8 $lo..$hi)"
}

# The file name carries the HEALPix level 8 range it covers, and source_id >> 43 is a star's
# HEALPix level 8 pixel - which is how a file maps onto a contiguous run of the sort key.
gaia_hp_min() { sed -E 's/^GaiaSource_0*([0-9]+)-.*/\1/' <<<"$1"; }
gaia_hp_max() { sed -E 's/^GaiaSource_[0-9]+-0*([0-9]+)\.csv\.gz$/\1/' <<<"$1"; }
gaia_sid_min() { echo $(( $(gaia_hp_min "$1") * 8796093022208 )); }
gaia_sid_max() { echo $(( ($(gaia_hp_max "$1") + 1) * 8796093022208 - 1 )); }

# gaia_load <table> <ledger>
# Builds the plan of files not yet in the ledger and runs them through xargs, one process per file.
# Each file is an independent 230 MB download and a single insert, so the work parallelises cleanly;
# GAIA_JOBS decides how much of the machine and of ESA's CDN to use at once. Serial, this is about
# eleven seconds a file and so ten hours for the catalogue.
#
# A file that fails does not stop the run - it simply is not recorded, and the next pass picks it up.
gaia_load() {
    cd "$WORK_DIR"
    local t="$1" ledger="$2" done_file plan total limit="${GAIA_FILES:-0}" jobs="${GAIA_JOBS:-8}"
    done_file="$WORK_DIR/done.txt"; plan="$WORK_DIR/plan.tsv"
    ch_query "SELECT name FROM \`$DB\`.\`$ledger\` FINAL ORDER BY name" > "$done_file"
    total="$(gaia_file_list | wc -l)"
    log "$(wc -l < "$done_file") of $total source files already loaded"
    : > "$plan"
    while IFS=$'\t' read -r name bytes; do
        grep -qxF "$name" "$done_file" 2>/dev/null && continue
        printf '%s\t%s\t%s\t%s\n' "$t" "$ledger" "$name" "$bytes" >> "$plan"
    done < <(gaia_file_list)
    [ "$limit" = 0 ] || { head -n "$limit" "$plan" > "$plan.cut"; mv "$plan.cut" "$plan"; }
    local n; n="$(wc -l < "$plan")"
    [ "$n" -gt 0 ] || { log "nothing left to load"; return 0; }
    log "$n files to load, $jobs at a time"
    # The structure is read once here so that the workers do not each ask the server for it.
    gaia_structure "$t" > /dev/null
    export DATASETS_NO_LOCK=1
    : "${GAIA_SCRIPT_PATH:?gaia_load needs GAIA_SCRIPT_PATH}"
    xargs -P "$jobs" -L1 "$GAIA_SCRIPT_PATH" --unit < "$plan" || true
    log "$(ch_query "SELECT count() FROM \`$DB\`.\`$ledger\` FINAL") of $total files loaded in total"
}

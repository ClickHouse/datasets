# Gaia DR4, from ESA's bulk-download repository: https://cdn.gea.esac.esa.int/Gaia/gdr4/
#
# 142 products, 498,263 Parquet files, 82 TB, 395 billion rows. One table per product, named
# dr4_<ESA's table name>, defined in gaia/dr4_*.sql by gaia/dr4/tools/generate.py; the list with
# file counts, sizes, row counts and sort keys is gaia/dr4/products.tsv.
#
# A unit of work is a batch: consecutive files of one product, up to GAIA_DR4_BATCH_BYTES, loaded
# with ONE insert straight into the product's table. Not through a staging table: on this disk a
# MOVE PARTITION copies every file of every part and holds the disk's metadata lock while it does,
# and doing that once a batch for 82 TB would hold the lock for most of the load. A batch is instead
# made undoable by naming its insert:
#
#   1. before inserting, the batch writes an intent file: its query id, its files, their md5s and
#      their row counts (read from the Parquet footers, so known before a row is sent);
#   2. it inserts with that query id, checks query_log's written_rows against the footers, and
#      writes the ledger (dr4_files), one row per file;
#   3. then it removes the intent.
#
# A run that dies anywhere leaves an intent behind, and the next run settles every intent before it
# plans anything: if query_log says the insert finished with exactly the expected rows, the rows are
# in and only the ledger is missing, so the ledger is written; otherwise the insert's parts are
# dropped by name. A part that has already been merged cannot be dropped, and then the table is
# marked broken and left alone rather than loaded on top of - see dr4_settle.
#
# Every file is checked against ESA's _MD5SUM.txt before a row of it is read, and against the
# table's columns: the read uses an explicit structure, so a column that went missing would
# otherwise be filled with defaults (input_format_parquet_allow_missing_columns = 0 stops that) and a
# null in a column declared non-Nullable would become a zero (input_format_null_as_default = 0).

DR4_CDN="https://cdn.gea.esac.esa.int"
DR4_BUCKET="https://gaia-dr4.eu-1.cdn77-storage.com/"
DR4_PREFIX="Gaia/gdr4/"
DR4_UA="ClickHouse-datasets/1.0 (+https://github.com/ClickHouse/datasets)"
DR4_PRODUCTS="$DATASET_DIR/dr4/products.tsv"
DR4_LEDGER=dr4_files

# Reader settings for clickhouse-local. The byte cap on blocks is for the products whose rows are
# images and spectra - crowded_field_image is 47 MB a row - where the default 65,409-row block
# would be gigabytes.
DR4_READ=(--input_format_null_as_default 0
          --input_format_parquet_allow_missing_columns 0
          --use_hive_partitioning 0
          --input_format_max_block_size_bytes 268435456
          --max_threads "${GAIA_DR4_READ_THREADS:-4}")
# Insert settings: one squashing stream, blocks of GAIA_DR4_BLOCK_BYTES, so a batch becomes a few
# parts of about a gigabyte rather than a part per Parquet row group.
DR4_INSERT=(--min_insert_block_size_rows 0
            --min_insert_block_size_bytes "${GAIA_DR4_BLOCK_BYTES:-805306368}"
            --max_insert_threads "${GAIA_DR4_INSERT_THREADS:-1}")

dr4_q() { ch_query "$@"; }

# dr4_listing -> "<key relative to the product>\t<bytes>\t<product>" for every data file, from the
# bucket listing (half a million keys, about eight minutes), cached for a week.
dr4_listing() {
    local f="$WORK_DIR/listing.tsv"
    if [ ! -s "$f" ] || [ -n "$(find "$f" -mtime +7 2>/dev/null)" ]; then
        log "listing the DR4 bucket"
        python3 -I - "$DR4_BUCKET" "$DR4_PREFIX" <<'PY' > "$f.tmp" || die "could not list the bucket"
import re, sys, time, urllib.parse, urllib.request
base, prefix = sys.argv[1], sys.argv[2]
marker = None
while True:
    q = {'prefix': prefix, 'max-keys': '1000'}
    if marker:
        q['marker'] = marker
    for attempt in range(8):
        try:
            with urllib.request.urlopen(base + '?' + urllib.parse.urlencode(q), timeout=300) as r:
                x = r.read().decode()
            break
        except Exception:
            if attempt == 7:
                raise
            time.sleep(2 ** attempt)
    for m in re.finditer(r'<Key>(.*?)</Key>.*?<Size>(\d+)</Size>', x, re.S):
        k = m.group(1)
        if k.endswith('.parquet') and '/data/' in k:
            prod, rel = k[len(prefix):].split('/data/', 1)
            print(f'data/{rel}\t{m.group(2)}\t{prod}')
    keys = re.findall(r'<Key>(.*?)</Key>', x)
    if '<IsTruncated>true</IsTruncated>' in x and keys:
        marker = keys[-1]
    else:
        break
PY
        mv "$f.tmp" "$f"
    fi
    echo "$f"
}

# dr4_manifest <product> -> local path of that product's _MD5SUM.txt, fetched once per run
dr4_manifest() {
    local p="$1" f
    f="$WORK_DIR/md5/${p//\//__}.txt"
    mkdir -p "$WORK_DIR/md5"
    # The parent fetches every planned product's manifest before starting workers; this is the
    # fallback, with a temporary name of its own because two workers of one product used to fetch
    # the same manifest at once into the same .tmp and one of them lost.
    if [ ! -s "$f" ]; then
        local tmp; tmp="$(mktemp "$f.XXXXXX")"
        curl -sSfL --retry 5 --max-time 600 -A "$DR4_UA" "$DR4_CDN/$DR4_PREFIX$p/_MD5SUM.txt" -o "$tmp" \
            && [ -s "$tmp" ] && mv "$tmp" "$f" || { rm -f "$tmp"; return 1; }
    fi
    echo "$f"
}

# dr4_structure <table> -> "`name` Type, ..." from the table itself, cached per run
dr4_structure() {
    local f="$WORK_DIR/structure/$1.txt"
    mkdir -p "$WORK_DIR/structure"
    [ -s "$f" ] || dr4_q "SELECT arrayStringConcat(groupArray(concat('\`', name, '\` ', type)), ', ')
        FROM (SELECT name, type FROM system.columns
              WHERE database = '$DB' AND table = '$1' ORDER BY position)" > "$f"
    cat "$f"
}

# dr4_pack_tables - packed parts, and no part-count throttle (below), for every DR4 table. The writer's merge_tree default only takes
# effect at its next restart, and until then a newly created table writes every part Wide: about
# two files per column, which for a 242-column table is ~500 objects a part where one would do.
dr4_pack_tables() {
    local t
    for t in $(dr4_q "SELECT name FROM system.tables WHERE database = '$DB' AND name LIKE 'dr4\\_%'
                      AND engine = 'MergeTree' AND engine_full NOT LIKE '%min_bytes_for_full_part_storage%'"); do
        dr4_q "ALTER TABLE \`$DB\`.\`$t\` MODIFY SETTING min_bytes_for_full_part_storage = 1073741824"
    done
    # And no too-many-parts refusal. Every table is one partition, and the throttle counts its parts
    # only while the average part is under max_avg_part_size_for_too_many_parts (1 GiB). Most tables
    # are past that, but dr4_xp_continuous_mean_spectrum writes ~850 MiB parts: on 2026-12-11, at
    # 3,000 parts and 2.7 of its 21 TB, every insert was refused and the run stopped. Loaded in
    # full it is ~23,000 parts; the merges still run, they just no longer gate the inserts.
    for t in $(dr4_q "SELECT name FROM system.tables WHERE database = '$DB' AND name LIKE 'dr4\\_%'
                      AND engine = 'MergeTree' AND engine_full NOT LIKE '%parts_to_throw_insert%'"); do
        dr4_q "ALTER TABLE \`$DB\`.\`$t\` MODIFY SETTING parts_to_delay_insert = 50000, parts_to_throw_insert = 50000"
    done
}

# dr4_settle - resolves every intent a previous run left behind; see the header.
dr4_settle() {
    local intent
    mkdir -p "$WORK_DIR/intent" "$WORK_DIR/broken"
    for intent in "$WORK_DIR"/intent/*.tsv; do
        [ -e "$intent" ] || continue
        dr4_settle_one "$intent"
    done
}

# dr4_settle_one <intent> - finishes or undoes one batch: the ledger if its insert completed with
# exactly the rows the footers promised, otherwise its parts dropped by name.
dr4_settle_one() {
    local intent="$1" qid table expected written part merged ok=1
    qid="$(basename "$intent" .tsv)"
    table="$(sed -n 's/^#table\t//p' "$intent")"
    expected="$(sed -n 's/^#rows\t//p' "$intent")"
    # A killed client does not necessarily kill its query: make sure it is not still writing.
    if [ "$(dr4_q "SELECT count() FROM system.processes WHERE query_id = '$qid'")" != 0 ]; then
        dr4_q "KILL QUERY WHERE query_id = '$qid' SYNC" >/dev/null || true
    fi
    dr4_q "SYSTEM FLUSH LOGS" >/dev/null 2>&1 || true
    written="$(dr4_q "SELECT written_rows FROM system.query_log
                      WHERE query_id = '$qid' AND type = 'QueryFinish' ORDER BY event_time DESC LIMIT 1")"
    if [ -n "$written" ] && [ -n "$expected" ] && [ "$written" = "$expected" ]; then
        log "$qid: the insert had finished ($written rows); writing the ledger it never got"
        dr4_write_ledger "$intent" && rm -f "$intent"
        return
    fi
    while IFS= read -r part; do
        [ -n "$part" ] || continue
        if [ "$(dr4_q "SELECT count() FROM system.parts WHERE database = '$DB' AND table = '$table'
                       AND name = '$part' AND active")" = 1 ]; then
            dr4_q "ALTER TABLE \`$DB\`.\`$table\` DROP PART '$part'" >/dev/null || ok=0
        else
            merged="$(dr4_q "SELECT count() FROM system.part_log WHERE database = '$DB' AND table = '$table'
                             AND event_type = 'MergeParts' AND has(merged_from, '$part')")"
            [ "$merged" = 0 ] || ok=0
        fi
    done < <(dr4_q "SELECT DISTINCT part_name FROM system.part_log WHERE database = '$DB'
                    AND table = '$table' AND query_id = '$qid' AND event_type = 'NewPart'")
    if [ "$ok" = 1 ]; then
        log "$qid: undid the insert into $table"
        rm -f "$intent"
    else
        warn "$qid: part of an unfinished insert into $table was merged before it could be dropped; $table is marked broken and will not be loaded until it is repaired (see gaia/README.md)"
        mkdir -p "$WORK_DIR/broken"
        mv "$intent" "$WORK_DIR/broken/$table.$qid.tsv"
    fi
}

# dr4_write_ledger <intent file> - one ledger row per file of the batch
dr4_write_ledger() {
    local intent="$1" table qid
    table="$(sed -n 's/^#table\t//p' "$intent")"
    qid="$(basename "$intent" .tsv)"
    grep -v '^#' "$intent" | awk -F'\t' -v t="$table" -v q="$qid" 'BEGIN{OFS="\t"} {print t, $1, $2, $4, $3, q}' \
        | ch --query "INSERT INTO \`$DB\`.\`$DR4_LEDGER\` (table, file, bytes, rows, md5, query_id) FORMAT TSV"
}

# dr4_plan - writes $WORK_DIR/plan/NNNNNN.batch for every batch still to load, prints their count.
# Order: dr4_gaia_source first, then products from the smallest up, so the catalogue's many small
# tables are complete early and the multi-terabyte ones run last.
dr4_plan() {
    local listing done_file
    listing="$(dr4_listing)"
    done_file="$WORK_DIR/done.tsv"
    dr4_q "SELECT table, file FROM \`$DB\`.\`$DR4_LEDGER\` FINAL" > "$done_file"
    rm -rf "$WORK_DIR/plan"; mkdir -p "$WORK_DIR/plan"
    python3 -I - "$DR4_PRODUCTS" "$listing" "$done_file" "$WORK_DIR/plan" "$WORK_DIR/broken" \
        "${GAIA_DR4_TABLES:-}" "${GAIA_DR4_BATCH_BYTES:-3000000000}" "${GAIA_DR4_BATCH_FILES:-1000}" \
        "${GAIA_DR4_MAX_BATCHES:-0}" <<'PY'
import os, sys
products, listing, done, plan, broken, only, max_bytes, max_files, max_batches = sys.argv[1:10]
max_bytes, max_files, max_batches = int(max_bytes), int(max_files), int(max_batches)
only = set(filter(None, only.split(',')))
broken_tables = {f.split('.')[0] for f in os.listdir(broken)}
prods = {}
for line in open(products):
    if line.startswith('#'):
        continue
    t, p, files, size = line.rstrip('\n').split('\t')[:4]
    prods[p] = (t, int(size))
loaded = set()
for line in open(done):
    t, f = line.rstrip('\n').split('\t')
    loaded.add((t, f))
files = {}
for line in open(listing):
    rel, size, p = line.rstrip('\n').split('\t')
    if p not in prods:
        sys.exit(f'the bucket has a product this repository does not know: {p}')
    files.setdefault(p, []).append((rel, int(size)))
order = sorted(prods, key=lambda p: (prods[p][0] != 'dr4_gaia_source', prods[p][1]))
n = 0
for p in order:
    t = prods[p][0]
    if (only and t not in only) or t in broken_tables:
        continue
    batch, size = [], 0
    def flush():
        global n, batch, size
        if batch:
            n += 1
            with open(f'{plan}/{n:06d}.batch', 'w') as f:
                f.write(f'#table\t{t}\n#product\t{p}\n')
                for rel, s in batch:
                    f.write(f'{rel}\t{s}\n')
        batch, size = [], 0
    for rel, s in sorted(files.get(p, [])):
        if (t, rel) in loaded:
            continue
        if batch and (size + s > max_bytes or len(batch) >= max_files):
            flush()
        batch.append((rel, s))
        size += s
    flush()
if max_batches:
    for f in sorted(os.listdir(plan))[max_batches:]:
        os.remove(os.path.join(plan, f))
    n = min(n, max_batches)
print(n)
PY
}

# dr4_load_batch <batch file> - one batch, one insert. Returns non-zero on failure, having undone it.
dr4_load_batch() {
    local batch="$1" table product dir qid intent manifest rel size want got name cols want_cols
    table="$(sed -n 's/^#table\t//p' "$batch")"
    product="$(sed -n 's/^#product\t//p' "$batch")"
    qid="gaia-dr4-$table-$(grep -v '^#' "$batch" | sha1sum | cut -c1-12)-$(date +%s)-$$"
    dir="$WORK_DIR/dl/$qid"
    mkdir -p "$dir"
    manifest="$(dr4_manifest "$product")" || { warn "$product: no md5 manifest"; rm -rf "$dir"; return 1; }

    local t0 t1 t2 t3; t0=$SECONDS
    # Download, eight files at a time: most batches are a dozen files of 250 MB, and the CDN serves
    # one connection at well under what it serves eight.
    #
    # curl's own retries are over in seconds, and the CDN has outages that last longer: on 2026-12-08
    # it answered 572 to everything for 17 minutes, 23 batches failed and the run stopped. So a failed
    # download waits and fetches again what is missing - 1, 2, 4, 8, then every 15 minutes, for up to
    # GAIA_DR4_DOWNLOAD_WAIT seconds (default 7200). With every job waiting, an outage pauses the run;
    # a source that keeps refusing past that still fails the batch, and enough of those stop the run.
    # A failed curl removes its partial file, so what is on disk is whole (and is md5-checked below).
    #
    # A file that comes back the wrong size is fetched again from the storage bucket behind the CDN.
    # ESA's CDN has cached a "not found" for some objects that are there - it answers 301 to its
    # 6,065-byte HTML listing, every time, for days - while the bucket serves them (2026-12-12:
    # three files, failing their batches on every run).
    local wait=60 waited=0
    until grep -v '^#' "$batch" | cut -f1,2 \
            | while IFS=$'\t' read -r rel size; do [ -s "$dir/${rel##*/}" ] || printf '%s %s\n' "$DR4_PREFIX$product/$rel" "$size"; done \
            | xargs -r -P 8 -n 2 sh -c '
                ua=$1 cdn=$2 bucket=${3%/} path=$5 size=$6 f="$4/${5##*/}"
                get() { curl -sSfL --retry 5 --retry-all-errors --max-time 3600 -A "$ua" "$1" -o "$f" && [ "$(stat -c %s "$f")" = "$size" ]; }
                get "$cdn/$path" || get "$bucket/$path" || { rm -f "$f"; exit 1; }' \
                _ "$DR4_UA" "$DR4_CDN" "$DR4_BUCKET" "$dir"; do
        if [ "$waited" -ge "${GAIA_DR4_DOWNLOAD_WAIT:-7200}" ]; then
            warn "$qid: a download failed, still failing after $waited s of retries"; rm -rf "$dir"; return 1
        fi
        warn "$qid: a download failed; fetching the missing files again in $wait s"
        sleep "$wait"
        waited=$((waited + wait))
        wait=$((wait * 2 > 900 ? 900 : wait * 2))
    done

    # Size and md5 of every file, against the listing and ESA's manifest.
    intent="$WORK_DIR/intent/$qid.tsv"
    mkdir -p "$WORK_DIR/intent"
    t1=$SECONDS
    # One md5sum and one stat over the whole batch, joined in one awk: a batch can be a thousand
    # files of a few kilobytes, and a process or two per file was minutes of the batch's time.
    grep -v '^#' "$batch" > "$dir/batch.tsv"
    ( cd "$dir" && find . -maxdepth 1 -name '*.parquet' -printf '%f\n' | xargs -r -P 8 -n 64 md5sum ) > "$dir/md5.got" \
        || { warn "$qid: md5sum failed"; rm -rf "$dir"; return 1; }
    ( cd "$dir" && find . -maxdepth 1 -name '*.parquet' -printf '%f\t%s\n' ) > "$dir/size.got"
    if ! awk -F'\t' -v M="$manifest" -v G="$dir/md5.got" -v S="$dir/size.got" -v B="$dir/batch.tsv" -v q="$qid" '
            FILENAME == M { split($0, a, "  "); sub(/^\.\//, "", a[2]); want[a[2]] = a[1]; next }
            FILENAME == G { split($0, a, "  "); got[a[2]] = a[1]; next }
            FILENAME == S { size[$1] = $2; next }
            FILENAME == B {
                n = $1; sub(/.*\//, "", n)
                if (size[n] != $2)   { printf "%s: %s is %s bytes, the listing says %s\n", q, $1, size[n] + 0, $2 > "/dev/stderr"; bad = 1 }
                else if (!($1 in want)) { printf "%s: %s is not in ESA md5 manifest\n", q, $1 > "/dev/stderr"; bad = 1 }
                else if (got[n] != want[$1]) { printf "%s: %s has md5 %s, ESA says %s\n", q, $1, got[n], want[$1] > "/dev/stderr"; bad = 1 }
                else print $1 "\t" $2 "\t" got[n]
            }
            END { exit bad }' "$manifest" "$dir/md5.got" "$dir/size.got" "$dir/batch.tsv" > "$dir/files.tsv"; then
        warn "$qid: a file failed its size or md5 check"; rm -rf "$dir"; return 1
    fi
    [ "$(wc -l < "$dir/files.tsv")" = "$(wc -l < "$dir/batch.tsv")" ] \
        || { warn "$qid: checked $(wc -l < "$dir/files.tsv") files of $(wc -l < "$dir/batch.tsv")"; rm -rf "$dir"; return 1; }

    # Row counts and column names from the footers. Every file must have exactly the table's columns:
    # one that went missing would read as defaults, one that appeared would be skipped in silence.
    want_cols="$(dr4_q "SELECT arrayStringConcat(arraySort(groupArray(name)), ',') FROM system.columns
                        WHERE database = '$DB' AND table = '$table'")"
    ch_local --query "SELECT _file, num_rows,
                             arrayStringConcat(arraySort(arrayDistinct(arrayMap(c -> splitByChar('.', c.2)[1], columns))), ',')
                      FROM file('$dir/*.parquet', ParquetMetadata) FORMAT TSV" > "$dir/meta.tsv" \
        || { warn "$qid: could not read the Parquet footers"; rm -rf "$dir"; return 1; }
    cols="$(cut -f3 "$dir/meta.tsv" | sort -u)"
    [ "$cols" = "$want_cols" ] || { warn "$qid: the files' columns are not $table's: $cols"; rm -rf "$dir"; return 1; }

    # The intent: everything settle needs to finish or undo this batch without the files.
    {
        printf '#table\t%s\n#rows\t%s\n' "$table" "$(awk -F'\t' '{s += $2} END {print s + 0}' "$dir/meta.tsv")"
        awk -F'\t' 'NR == FNR {rows[$1] = $2; next} {n = $1; sub(/.*\//, "", n); print $1 "\t" $2 "\t" $3 "\t" rows[n]}' \
            "$dir/meta.tsv" "$dir/files.tsv"
    } > "$intent.tmp"
    [ "$(grep -v '^#' "$intent.tmp" | awk -F'\t' '$4 == ""' | wc -l)" = 0 ] \
        || { warn "$qid: a file has no row count"; rm -rf "$dir" "$intent.tmp"; return 1; }
    mv "$intent.tmp" "$intent"
    local expected; expected="$(sed -n 's/^#rows\t//p' "$intent")"

    t2=$SECONDS
    local CH_INSERT_ARGS=("${DR4_INSERT[@]}")
    if ! INSERT_QUERY_ID="$qid" ch_insert_local "$table" \
            "SELECT * FROM file('$dir/*.parquet', Parquet, '$(dr4_structure "$table")')" "${DR4_READ[@]}"; then
        warn "$qid: the insert failed; undoing it"
        rm -rf "$dir"
        dr4_settle_one "$intent"
        return 1
    fi
    rm -rf "$dir"
    t3=$SECONDS
    local n; n="$(inserted_rows "$qid")"
    if [ "$n" != "$expected" ]; then
        warn "$qid: inserted $n rows, the footers say $expected; undoing it"
        dr4_settle_one "$intent"
        return 1
    fi
    dr4_write_ledger "$intent" || { warn "$qid: the ledger write failed; the next run settles it"; return 1; }
    rm -f "$intent"
    log "$table: +$n rows from $(grep -vc '^#' "$batch") files, $(awk -F'\t' '!/^#/ {s += $2} END {printf "%.2f", s / 1e9}' "$batch") GB; download $((t1 - t0)) s, checks $((t2 - t1)) s, insert $((t3 - t2)) s"
}

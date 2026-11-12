# small_graphs: generate every graph on up to eleven vertices with nauty and annotate it.
#
# Nothing is downloaded except McKay's count tables, which are what the result is checked
# against. The graphs themselves are generated: `geng` is the program that defines this list,
# the published .g6 files are its output, and regenerating is both faster than fetching 373 MB
# of incremental sparse6 and verifiable against the counts.

SG_MAX_N="${SG_MAX_N:-11}"
SG_JOBS="${SG_JOBS:-16}"
SG_COUNTS_URL="${SG_COUNTS_URL:-https://users.cecs.anu.edu.au/~bdm/data/graphcounts.txt}"

# The seventeen properties countg is asked for, in the order small_graphs.sql declares them.
# The order matters twice: countg prints them in the order they are given, and g6row.c reads
# them positionally.
SG_KEYS=(--e --d --D --cc --c --b --r --E --g --z --Z --T --W --k --h --a --o)

sg_build() { gcc -O2 -o "$WORK_DIR/g6row" "$DATASET_DIR/g6row.c"; }

sg_nauty_version() { nauty-geng --help 2>&1 | grep -oE 'nauty [0-9.]+' | head -1; }

# sg_expected <n>   how many graphs McKay says there are
sg_expected() {
    awk -v n="$1" '$1 == "totals" && $3 == "n=" n { print $6 }' "$WORK_DIR/graphcounts.txt"
}

sg_fetch_counts() {
    fetch "$SG_COUNTS_URL" "$WORK_DIR/graphcounts.txt"
    r2_upload "$WORK_DIR/graphcounts.txt" "$(r2_raw_prefix graphcounts.txt)"
}

# sg_counts   the published census, including the n = 12..30 rows that can never be enumerated
sg_counts() {
    # "Counts for n=12" opens a block; each line inside is "edges connected all"; the block
    # ends with "totals for n=12 : connected all", which is stored with a NULL edge count.
    awk 'BEGIN { OFS = "\t" }
         /^ *Counts for n=/ { split($NF, a, "="); n = a[2]; next }
         /^ *totals for n=/ { print n, "\\N", $5, $6; n = ""; next }
         n != "" && NF == 3 { print n, $1, $2, $3 }' \
        "$WORK_DIR/graphcounts.txt" > "$WORK_DIR/counts.tsv"
    full_load_file small_graph_counts "$WORK_DIR/counts.tsv" TSV
}

# sg_generate <n> <staging>
# geng twice and paste the two streams: countg does not emit the graph6 string it was given,
# and geng's output is a deterministic function of its arguments, so the second run lines up
# with the first row for row. geng is about a tenth of the cost of countg, so the duplicate
# work is cheaper than buffering a billion lines to disk.
#
# Sharded with geng's own res/mod, which is an exact partition - verified, the shards' union
# is the whole list - so the shards can run as independent pipelines into the same staging
# table.
sg_generate() {
    local n="$1" s="$2" jobs="$SG_JOBS" i pids=() rc=0
    [ "$n" -le 7 ] && jobs=1
    log "generating n=$n in $jobs shards"
    for ((i = 0; i < jobs; i++)); do
        (
            if [ "$jobs" = 1 ]; then
                paste <(nauty-geng -q "$n") \
                      <(nauty-geng -q "$n" | nauty-countg -q -V -2 "${SG_KEYS[@]}")
            else
                paste <(nauty-geng -q "$n" "$i/$jobs") \
                      <(nauty-geng -q "$n" "$i/$jobs" | nauty-countg -q -V -2 "${SG_KEYS[@]}")
            fi | "$WORK_DIR/g6row" 2>/dev/null \
               | ch --min_insert_block_size_rows 4000000 --max_insert_threads 2 \
                    --query "INSERT INTO \`$DB\`.\`$s\` FORMAT RowBinary"
        ) &
        pids+=($!)
    done
    for i in "${pids[@]}"; do wait "$i" || rc=1; done
    [ "$rc" = 0 ] || die "a shard of n=$n failed"
}

# sg_load   every n into one staging table, then one swap
sg_load() {
    local s n got want
    s="$(create_staging small_graphs)"
    for ((n = 1; n <= SG_MAX_N; n++)); do
        sg_generate "$n" "$s"
        got="$(ch_query "SELECT count() FROM \`$DB\`.\`$s\` WHERE n = $n")"
        want="$(sg_expected "$n")"
        [ "$got" = "$want" ] || die "n=$n: generated $got graphs, McKay says $want"
        log "n=$n: $got graphs, matching the published count"
        ch_query "INSERT INTO \`$DB\`.small_graph_files (n, graphs, expected, nauty_version)
                  VALUES ($n, $got, $want, '$(sg_nauty_version)')"
    done
    replace_from_staging small_graphs "$s" move
}

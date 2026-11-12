# h2o db-benchmark: generate the groupby data with the benchmark's own R script and load it.
#
# There is nothing to download. The benchmark ships a generator rather than files, and no copy of
# the 1e9 CSVs is published anywhere - DuckDB Labs regenerate them on the benchmark machine. So
# the provenance of this dataset is the generator's git revision plus the arguments, and the seed
# is inside the script (108).

H2O_REPO="${H2O_REPO:-https://github.com/duckdblabs/db-benchmark.git}"
# Address-space cap for the R process. The generator holds the whole table in memory before it
# writes anything - at 1e9 rows that is 52 GB of columns plus the pool of distinct id3 strings,
# which for K=2 is five hundred million of them - and this machine is also running loaders. A
# ulimit makes R fail its own allocation with "cannot allocate vector" instead of letting the
# kernel's OOM killer pick a victim, and the victim it picks is usually the database.
H2O_MEM_GB="${H2O_MEM_GB:-150}"
H2O_THREADS="${H2O_THREADS:-16}"

# h2o_checkout -> prints the revision
h2o_checkout() {
    local d="$WORK_DIR/db-benchmark"
    if [ -d "$d/.git" ]; then (cd "$d" && git fetch -q --depth 1 origin && git reset -q --hard origin/HEAD)
    else git clone -q --depth 1 "$H2O_REPO" "$d"; fi
    (cd "$d" && git rev-parse HEAD)
}

# h2o_csv_name <N> <K> <nas> <sort>   the name the generator will choose
h2o_csv_name() { echo "G1_$1_$2_$3_$4.csv"; }

# h2o_generate <N> <K> <nas> <sort>
# Runs the benchmark's script unmodified, in its own directory, and leaves the CSV there.
# Resumable: a CSV that is already complete is kept.
h2o_generate() {
    local n="$1" k="$2" nas="$3" srt="$4"
    local d="$WORK_DIR/db-benchmark" f; f="$(h2o_csv_name "$n" "$k" "$nas" "$srt")"
    if [ -s "$d/$f" ] && [ -f "$d/$f.done" ]; then log "generate $f: already there"; return 0; fi
    rm -f "$d/$f" "$d/$f.done"
    log "generating $f (N=$n K=$k NAs=$nas sorted=$srt)"
    ( cd "$d" && ulimit -v $((H2O_MEM_GB * 1024 * 1024)) \
      && R_DATATABLE_NUM_THREADS="$H2O_THREADS" Rscript _data/groupby-datagen.R "$n" "$k" "$nas" "$srt" )
    [ -s "$d/$f" ] || die "generator produced no $f"
    touch "$d/$f.done"
    log "generated $f: $(stat -c %s "$d/$f") bytes"
}

# h2o_load <table> <csv> [nullable]
# Streams the CSV straight at the server, which parses it in parallel - 50 GB through the client
# socket is cheaper than parsing it here and sending Native.
#
# `format_csv_null_representation = ''` is what makes the 5%-NAs variant arrive as NULLs. fwrite
# writes an NA as an empty unquoted field, and ClickHouse's default null representation in CSV is
# `\N`, so without this every blank id column would load as an empty string and every blank v
# column would fail to parse. It is safe here because the generator never writes a genuinely
# empty string: ids are `idNNN`, and the v columns are numeric.
h2o_load() {
    local t="$1" f="$2" nullable="${3:-0}" s
    s="$(create_staging "$t")"
    local -a opts=(--input_format_parallel_parsing 1 --max_insert_threads 8
                   --min_insert_block_size_rows 10000000 --max_memory_usage 40000000000)
    [ "$nullable" = 1 ] && opts+=(--format_csv_null_representation '')
    ch "${opts[@]}" --query "INSERT INTO \`$DB\`.\`$s\` FORMAT CSVWithNames" < "$f"
    replace_from_staging "$t" "$s" move
}

# h2o_ledger <table> <name> <N> <K> <nas> <sort> <revision> <csv bytes>
h2o_ledger() {
    ch_query "INSERT INTO \`$DB\`.h2o_datasets
              (name, task, rows, k, na_pct, sorted, generator_revision, csv_bytes)
              VALUES ('$2', 'groupby', $3, $4, $5, $6, '$7', $8)"
}

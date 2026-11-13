# amplab: regenerate the Big Data Benchmark's tables, because the originals are gone.
#
# s3://big-data-benchmark answers 403 to everything and amplab.cs.berkeley.edu/benchmark is a
# 404 - see the README. gen.c rebuilds data of the same shape from the specification that did
# survive: the scale table on the benchmark page, and Intel HiBench's generator, which is what
# Berkeley used and which is still readable at Intel-bigdata/HiBench.
#
#   AMPLAB_ONLY="tiny 1node"   only these scales
#   AMPLAB_SEED                not a knob: the generator is a pure function of the page id, so
#                              a given scale is reproducible byte for byte without one

# scale : rankings rows : uservisits rows, from the published table.
AMPLAB_SCALES="${AMPLAB_SCALES:-tiny:1200:10000 1node:18000000:155000000 5nodes:90000000:775000000}"

amplab_build() { gcc -O2 -o "$WORK_DIR/gen" "$DATASET_DIR/gen.c" -lm; }

# amplab_load <table suffix> <scale> <pages> <visits>
# The generator writes TSV to a pipe and the server parses it; nothing is staged on disk,
# which for the 128 GB of 5nodes uservisits is the difference between needing the space and
# not. min_insert_block_size_rows keeps the part count down over 775 million rows.
amplab_load() {
    local what="$1" scale="$2" pages="$3" visits="$4"
    local table="amplab_${what}_${scale}" s
    s="$(create_staging "$table")"
    log "generating $table ($( [ "$what" = rankings ] && echo "$pages" || echo "$visits") rows)"
    "$WORK_DIR/gen" "$what" "$pages" "$visits" "$DATASET_DIR/dict" 2>"$WORK_DIR/$table.n" \
        | ch --input_format_parallel_parsing 1 --max_insert_threads 8 \
             --min_insert_block_size_rows 8000000 --max_memory_usage 40000000000 \
             --query "INSERT INTO \`$DB\`.\`$s\` FORMAT TSV" \
        || die "$table: insert failed"
    replace_from_staging "$table" "$s" move
    log "$table: $(table_rows "$table") rows"
}

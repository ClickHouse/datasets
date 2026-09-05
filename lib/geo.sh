# Helpers for the "adsb.exposed"-style geospatial tables (Web Mercator columns, Morton-ordered key, sampled companions).
# geo_rebuild <table> "<SELECT ...>" [sample tables...]: loads a new version into staging, derives the
# sample tables (10% / 1% by name suffix) from it, and swaps everything in.
geo_rebuild() {
    local t="$1" q="$2"; shift 2
    local s; s="$(create_staging "$t")"
    ch_query "INSERT INTO \`$DB\`.\`$s\` $q"
    log "$t: $(table_rows "$s") rows loaded into staging"
    local st mod ss
    for st in "$@"; do
        case "$st" in *_sample100) mod=100 ;; *_sample10) mod=10 ;; *) die "unknown sample table name $st" ;; esac
        ss="$(create_staging "$st")"
        ch_query "INSERT INTO \`$DB\`.\`$ss\` SELECT * FROM \`$DB\`.\`$s\` WHERE rand() % $mod = 0 SETTINGS max_insert_threads = 8"
        replace_from_staging "$st" "$ss"
    done
    replace_from_staging "$t" "$s"
}
GEO_LOAD_SETTINGS="max_insert_threads = 16, max_insert_block_size = 4194304, min_insert_block_size_rows = 4194304, min_insert_block_size_bytes = 536870912"

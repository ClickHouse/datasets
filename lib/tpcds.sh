#!/usr/bin/env bash
# TPC-DS generation, shared by tpcds_sf1, tpcds_sf10 and tpcds_sf100.
#
# DuckDB's `tpcds` extension generates the data, not the tpcds-kit that ClickHouse's own
# documentation still points at. The kit is K&R-era C and no longer compiles on a current
# toolchain: GCC 14 turned implicit-int and incompatible-pointer-types from warnings into
# errors, -fno-common has been the default since GCC 10, and C23 made `()` mean "no parameters"
# rather than "unspecified", so `make` dies three different ways on GCC 15. It also wants flex,
# bison and a compiler on the machine, and emits pipe-delimited .dat that has to be parsed back.
#
# The extension is a pinned binary that needs none of that, and it is faster: scale factor 1 in
# 3.6 seconds and scale factor 10 in 60, including the Parquet export. Typed Parquet also means
# the column types come from the generator rather than from guessing at CSV.
#
# It is more correct, too. The pre-generated .dat files under
# clickhouse-datasets.s3.amazonaws.com/ds/ are convenient but ad hoc - one file per table where
# the names claim ten, a stray tpcds.tar, utf8_store and utf8_customer that are not TPC-DS
# tables at all - and scale factor 1 store_sales holds 2,878,334 rows where the specification
# says 2,880,404. The extension gives exactly 2,880,404, and 28,800,991 at scale factor 10.
#
# DUCKDB_VERSION is pinned because the generator is the definition of the data: moving to a
# version that generates something different would silently change what the benchmark measures.
DUCKDB_VERSION="${DUCKDB_VERSION:-v2.0.0}"

# duckdb_cli -> path to the pinned CLI, fetching it into WORK_DIR on first use
duckdb_cli() {
    local dir="$WORK_DIR/duckdb" bin="$WORK_DIR/duckdb/duckdb" arch
    if [ ! -x "$bin" ]; then
        case "$(uname -m)" in
            aarch64|arm64) arch=arm64 ;;
            x86_64|amd64)  arch=amd64 ;;
            *) die "no DuckDB build for $(uname -m)" ;;
        esac
        mkdir -p "$dir"
        fetch "https://github.com/duckdb/duckdb/releases/download/$DUCKDB_VERSION/duckdb-cli-linux-$arch.tar.gz" \
              "$dir/duckdb.tar.gz" || die "could not download DuckDB $DUCKDB_VERSION"
        tar xzf "$dir/duckdb.tar.gz" -C "$dir" || die "could not unpack DuckDB"
        rm -f "$dir/duckdb.tar.gz"
        [ -x "$bin" ] || die "DuckDB archive did not contain the CLI"
    fi
    echo "$bin"
}

# tpcds_generate <scale factor>
# Writes one zstd Parquet file per table into $WORK_DIR/parquet, and removes the DuckDB database
# afterwards: it is as large as the Parquet and nothing reads it again.
tpcds_generate() {
    local sf="$1" out="$WORK_DIR/parquet" db="$WORK_DIR/tpcds.duckdb" duck
    if [ -f "$out/.generated" ]; then log "scale factor $sf already generated"; return 0; fi
    duck="$(duckdb_cli)"
    rm -rf "$out" "$db" "$db".wal "$WORK_DIR/duckdb-tmp"
    mkdir -p "$WORK_DIR/duckdb-tmp"
    log "generating scale factor $sf with DuckDB $DUCKDB_VERSION"
    # A disk-backed database with a memory limit, so scale factor 100 cannot take the machine:
    # it spills to duckdb-tmp instead. `-no-agent` because the CLI otherwise notices AI_AGENT in
    # the environment and writes its own commentary into stdout.
    "$duck" -no-agent "$db" -c "
        SET memory_limit = '${TPCDS_MEMORY:-32GB}';
        SET temp_directory = '$WORK_DIR/duckdb-tmp';
        INSTALL tpcds; LOAD tpcds;
        CALL dsdgen(sf = $sf);
        EXPORT DATABASE '$out' (FORMAT parquet, COMPRESSION zstd);
    " >/dev/null || die "DuckDB could not generate scale factor $sf"
    rm -rf "$db" "$db".wal "$WORK_DIR/duckdb-tmp"
    # EXPORT DATABASE writes schema.sql and load.sql beside the Parquet; they describe DuckDB's
    # own tables and would be mirrored to the public bucket for no reason.
    rm -f "$out/schema.sql" "$out/load.sql"
    touch "$out/.generated"
    log "generated $(ls "$out"/*.parquet | wc -l) tables, $(du -sh "$out" | cut -f1)"
}

# tpcds_load <dataset prefix, e.g. tpcds_sf10>
# One staging table per target, loaded from its Parquet file and swapped in. The file is piped
# through the client rather than read with file(): the server runs as `clickhouse` and cannot
# read anything under /home/ubuntu.
tpcds_load() {
    local prefix="$1" f t src s
    for f in "$DATASET_DIR/${prefix}_"*.sql; do
        t="$(basename "$f" .sql)"; src="${t#${prefix}_}"
        [ -f "$WORK_DIR/parquet/$src.parquet" ] || die "$t: no Parquet file for $src"
        s="$(create_staging "$t")"
        log "loading $t"
        ch --query "INSERT INTO \`$DB\`.\`$s\` FORMAT Parquet" < "$WORK_DIR/parquet/$src.parquet" \
            || die "$t: the insert failed"
        replace_from_staging "$t" "$s"
        log "$t: $(printf "%'d" "$(table_rows "$t")") rows"
    done
}

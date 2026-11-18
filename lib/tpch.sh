#!/usr/bin/env bash
# TPC-H generation for the scale factors nobody has published.
#
# tpch_sf1, tpch_sf10 and tpch_sf100 read pre-generated .tbl from
# clickhouse-datasets.s3.amazonaws.com/h/. That bucket stops at 100, so scale 1000 is generated
# here, with DuckDB's tpch extension for the same reasons tpcds uses it: a pinned binary, no
# compiler on the machine, and typed Parquet instead of pipe-delimited text.
#
# A terabyte of TPC-H will not fit on this disk in one piece, so it is generated in slices.
# `dbgen(sf, children = N, step = i)` partitions **every** table, not only the large ones -
# at sf 1 with children 4, each step yields about 1.5 M lineitem rows and 7 of the 25 nations -
# so the slices are appended and the union is the whole benchmark. Steps are numbered from 0.
TPCH_DUCKDB_VERSION="${TPCH_DUCKDB_VERSION:-v2.0.0}"

tpch_duckdb_cli() {
    local dir="$WORK_DIR/duckdb" bin="$WORK_DIR/duckdb/duckdb" arch
    if [ ! -x "$bin" ]; then
        case "$(uname -m)" in
            aarch64|arm64) arch=arm64 ;;
            x86_64|amd64)  arch=amd64 ;;
            *) die "no DuckDB build for $(uname -m)" ;;
        esac
        mkdir -p "$dir"
        fetch "https://github.com/duckdb/duckdb/releases/download/$TPCH_DUCKDB_VERSION/duckdb-cli-linux-$arch.tar.gz" \
              "$dir/duckdb.tar.gz" || die "could not download DuckDB $TPCH_DUCKDB_VERSION"
        tar xzf "$dir/duckdb.tar.gz" -C "$dir" || die "could not unpack DuckDB"
        rm -f "$dir/duckdb.tar.gz"
    fi
    echo "$bin"
}

TPCH_TABLES="customer lineitem nation orders part partsupp region supplier"

# tpch_generate_load <scale factor> <prefix> <children>
# Staging tables are made once and appended to slice by slice, so a failure half way leaves the
# published tables untouched and the next run starts clean.
tpch_generate_load() {
    local sf="$1" p="$2" children="$3" duck step t out db
    duck="$(tpch_duckdb_cli)"
    declare -A staging
    for t in $TPCH_TABLES; do staging[$t]="$(create_staging "${p}_$t")"; done

    for step in $(seq 0 $((children - 1))); do
        out="$WORK_DIR/slice"; db="$WORK_DIR/slice.duckdb"
        rm -rf "$out" "$db" "$db".wal "$WORK_DIR/duckdb-tmp"; mkdir -p "$WORK_DIR/duckdb-tmp"
        "$duck" -no-agent "$db" -c "
            SET memory_limit = '${TPCH_MEMORY:-32GB}';
            SET temp_directory = '$WORK_DIR/duckdb-tmp';
            INSTALL tpch; LOAD tpch;
            CALL dbgen(sf = $sf, children = $children, step = $step);
            EXPORT DATABASE '$out' (FORMAT parquet, COMPRESSION zstd);" >/dev/null \
            || die "DuckDB failed on slice $step of $children"
        for t in $TPCH_TABLES; do
            [ -s "$out/$t.parquet" ] || continue
            ch --query "INSERT INTO \`$DB\`.\`${staging[$t]}\` FORMAT Parquet" < "$out/$t.parquet" \
                || die "slice $step: the $t insert failed"
        done
        rm -rf "$out" "$db" "$db".wal "$WORK_DIR/duckdb-tmp"
        [ $(( (step + 1) % 10 )) -ne 0 ] || log "slice $((step + 1))/$children, $(printf "%'d" "$(table_rows "${staging[lineitem]}")") lineitem rows so far"
    done

    for t in $TPCH_TABLES; do
        replace_from_staging "${p}_$t" "${staging[$t]}"
        log "${p}_$t: $(printf "%'d" "$(table_rows "${p}_$t")") rows"
    done
}

#!/usr/bin/env bash
# runner: machine
# cpu: 16
# memory: 128G
# disk: 500G
# mode: once
# timeout: 24h
# Generates the Star Schema Benchmark at scale factor 100 with ssb-dbgen and loads it, then builds the flat table.
source "$(dirname "${BASH_SOURCE[0]}")/../../lib/common.sh"
dataset_init
ensure_prereqs clickhouse aws git make gcc
create_tables
SF="${SSB_SCALE:-100}"
cd "$WORK_DIR"
[ -d ssb-dbgen ] || git clone -q https://github.com/vadimtk/ssb-dbgen.git
# ssb-dbgen is K&R-era C and a current compiler rejects it three ways, so the flags say which
# era to read it in. GCC 14 made implicit-int, implicit-function-declaration, int-conversion
# and incompatible-pointer-types errors rather than warnings; -fno-common has been the default
# since GCC 10, and this code has tentative definitions of the same global in several
# translation units; and C23, the default since GCC 15, made `()` mean "takes no arguments"
# instead of "unspecified", which breaks every call through tdefs[].loader. -Wno-error= rather
# than -fpermissive because -fpermissive only applies to C from GCC 14 on, and these are
# accepted and ignored by older compilers. TPC-DS escaped all this by moving to DuckDB; the
# Star Schema Benchmark has no equivalent, so it keeps its generator.
(cd ssb-dbgen && make -s CC="${CC:-gcc} -std=gnu17 -fcommon \
    -Wno-error=implicit-function-declaration -Wno-error=implicit-int \
    -Wno-error=int-conversion -Wno-error=incompatible-pointer-types" >/dev/null)
for t in c l p s d; do
    case $t in c) f=customer ;; l) f=lineorder ;; p) f=part ;; s) f=supplier ;; d) f=date ;; esac
    [ -f "ssb-dbgen/$f.tbl" ] || (cd ssb-dbgen && ./dbgen -s "$SF" -T "$t" -f -q)
    r2_upload "ssb-dbgen/$f.tbl" "$(r2_raw_prefix "sf$SF/$f.tbl")"
    s="$(create_staging "ssb_$f")"
    ch --query "INSERT INTO \`$DB\`.\`$s\` FORMAT CSV" < "ssb-dbgen/$f.tbl"
    replace_from_staging "ssb_$f" "$s"
    log "ssb_$f: $(table_rows "ssb_$f") rows"
    rm -f "ssb-dbgen/$f.tbl"
done
log "building ssb_lineorder_flat"
full_load ssb_lineorder_flat "
SELECT
    l.LO_ORDERKEY AS LO_ORDERKEY, l.LO_LINENUMBER AS LO_LINENUMBER, l.LO_CUSTKEY AS LO_CUSTKEY, l.LO_PARTKEY AS LO_PARTKEY,
    l.LO_SUPPKEY AS LO_SUPPKEY, l.LO_ORDERDATE AS LO_ORDERDATE, l.LO_ORDERPRIORITY AS LO_ORDERPRIORITY,
    l.LO_SHIPPRIORITY AS LO_SHIPPRIORITY, l.LO_QUANTITY AS LO_QUANTITY, l.LO_EXTENDEDPRICE AS LO_EXTENDEDPRICE,
    l.LO_ORDTOTALPRICE AS LO_ORDTOTALPRICE, l.LO_DISCOUNT AS LO_DISCOUNT, l.LO_REVENUE AS LO_REVENUE,
    l.LO_SUPPLYCOST AS LO_SUPPLYCOST, l.LO_TAX AS LO_TAX, l.LO_COMMITDATE AS LO_COMMITDATE, l.LO_SHIPMODE AS LO_SHIPMODE,
    c.C_NAME AS C_NAME, c.C_ADDRESS AS C_ADDRESS, c.C_CITY AS C_CITY, c.C_NATION AS C_NATION, c.C_REGION AS C_REGION,
    c.C_PHONE AS C_PHONE, c.C_MKTSEGMENT AS C_MKTSEGMENT,
    s.S_NAME AS S_NAME, s.S_ADDRESS AS S_ADDRESS, s.S_CITY AS S_CITY, s.S_NATION AS S_NATION, s.S_REGION AS S_REGION, s.S_PHONE AS S_PHONE,
    p.P_NAME AS P_NAME, p.P_MFGR AS P_MFGR, p.P_CATEGORY AS P_CATEGORY, p.P_BRAND AS P_BRAND, p.P_COLOR AS P_COLOR,
    p.P_TYPE AS P_TYPE, p.P_SIZE AS P_SIZE, p.P_CONTAINER AS P_CONTAINER,
    d.D_YEAR AS D_YEAR, d.D_YEARMONTHNUM AS D_YEARMONTHNUM, d.D_YEARMONTH AS D_YEARMONTH, d.D_WEEKNUMINYEAR AS D_WEEKNUMINYEAR
FROM \`$DB\`.ssb_lineorder AS l
INNER JOIN \`$DB\`.ssb_customer AS c ON c.C_CUSTKEY = l.LO_CUSTKEY
INNER JOIN \`$DB\`.ssb_supplier AS s ON s.S_SUPPKEY = l.LO_SUPPKEY
INNER JOIN \`$DB\`.ssb_part AS p ON p.P_PARTKEY = l.LO_PARTKEY
INNER JOIN \`$DB\`.ssb_date AS d ON d.D_DATEKEY = l.LO_ORDERDATE
SETTINGS max_memory_usage = 60000000000, max_insert_threads = 8"
log "ssb_lineorder_flat: $(table_rows ssb_lineorder_flat) rows"

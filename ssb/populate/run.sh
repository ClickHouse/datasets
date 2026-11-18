#!/usr/bin/env bash
# runner: inline
# mode: once
# timeout: 24h
# disk: 20G
# Loads the Star Schema Benchmark at scale factor 100 and builds the flat table.
#
# The four fact and dimension tables come pre-generated from ClickHouse's own public bucket.
# `date` does not - it is not published there - so it is the one table still made locally, and
# ssb-dbgen generates it without complaint.
#
# Generating the rest was the original plan and it does not work here. ssb-dbgen is K&R-era C:
# it needs flags to compile at all on GCC 15 (implicit-int, implicit-function-declaration,
# int-conversion and incompatible-pointer-types became errors in GCC 14; -fno-common has been
# the default since GCC 10 and this code has tentative definitions of the same global in several
# files; and C23 made `()` mean "no arguments" rather than "unspecified"). With those it builds,
# and then `-T p` segfaults at every scale factor, including 1, while `-T c`, `-T l`, `-T s` and
# `-T d` are fine. Under gdb: mk_part -> pick_str -> strcpy from p_types_set.list, which by then
# holds 0xaaaaaaac4de1 - an odd address, so the pointer load faults on aarch64 where x86 would
# have shrugged. The distribution itself loads correctly (count = 150, as dists.dss declares),
# so something overwrites that pointer between load and use. No published fork fixes it: the
# "apple silicon" one only swaps macOS headers.
#
# The bucket data is the same generator's output at the same scale, and all four tables come
# from one generation - which matters, because lineorder's keys have to resolve against part,
# supplier and customer.
source "$(dirname "${BASH_SOURCE[0]}")/../../lib/common.sh"
dataset_init
ensure_prereqs clickhouse git make gcc
create_tables
SF="${SSB_SCALE:-100}"
SSB_URL="https://clickhouse-public-datasets.s3.amazonaws.com/ssb/original/$SF"
cd "$WORK_DIR"

# Two things about these files that their `.tbl` name does not suggest. They are comma-separated
# with quoted strings - ordinary CSV, not the pipe-delimited form dbgen writes - and every row
# ends in a trailing comma, so the reader sees one column more than the table has.
#
# So the structure is taken from the target table and a throwaway column is appended to absorb
# that last empty field, which `SELECT * EXCEPT` then drops. Reading with an explicit structure
# rather than letting CSV inference guess is worth it on its own: inference reads a sample and
# commits, and these columns are exactly the kind it gets wrong.
for f in customer part supplier lineorder; do
    # Sorted by position inside the aggregate, not with ORDER BY: groupArray takes its input in
    # whatever order the threads deliver, and a structure with the columns shuffled would read
    # every field into the wrong one.
    struct="$(ch_query "SELECT arrayStringConcat(arrayMap(x -> x.2,
                            arraySort(x -> x.1, groupArray((position, name || ' ' || type)))), ', ')
                        FROM system.columns WHERE database = '$DB' AND table = 'ssb_$f'")"
    full_load "ssb_$f" "SELECT * EXCEPT ssb_trailing_field
        FROM s3('$SSB_URL/$f.tbl.xz', NOSIGN, CSV, '$struct, ssb_trailing_field String')
        SETTINGS input_format_defaults_for_omitted_fields = 1, input_format_csv_empty_as_default = 1, max_insert_threads = 8"
    log "ssb_$f: $(printf "%'d" "$(table_rows "ssb_$f")") rows"
done

# The date dimension, the one table the bucket does not carry. 2,556 rows covering 1992-1998,
# and `-T d` is the generator path that works.
if [ "$(table_rows ssb_date)" = 0 ]; then
    [ -d ssb-dbgen ] || git clone -q https://github.com/vadimtk/ssb-dbgen.git
    (cd ssb-dbgen && make -s CC="${CC:-gcc} -std=gnu17 -fcommon \
        -Wno-error=implicit-function-declaration -Wno-error=implicit-int \
        -Wno-error=int-conversion -Wno-error=incompatible-pointer-types" >/dev/null)
    [ -f ssb-dbgen/date.tbl ] || (cd ssb-dbgen && ./dbgen -s "$SF" -T d -f -q)
    s="$(create_staging ssb_date)"
    ch --format_csv_delimiter '|' --input_format_csv_empty_as_default 1 \
       --input_format_defaults_for_omitted_fields 1 \
       --query "INSERT INTO \`$DB\`.\`$s\` FORMAT CSV" < ssb-dbgen/date.tbl
    replace_from_staging ssb_date "$s"
    log "ssb_date: $(table_rows ssb_date) rows"
fi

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

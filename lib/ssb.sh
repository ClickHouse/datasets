#!/usr/bin/env bash
# The Star Schema Benchmark at one scale factor. Shared by ssb_sf1, ssb_sf10, ssb_sf100 and
# ssb_sf1000, which differ only in how much of it there is.
#
# Four of the five tables come pre-generated from ClickHouse's own public bucket, at every scale
# the benchmark is usually run at. The fifth, `date`, is not published there and is made locally.
#
# Generating the rest was the original plan and it does not work on this machine. ssb-dbgen is
# K&R-era C that needs four -Wno-error flags, -fcommon and -std=gnu17 to compile on GCC 15 at
# all, and with those it still segfaults on `-T p` at every scale factor including 1. Under gdb:
# mk_part -> pick_str -> strcpy from p_types_set.list, which by then holds 0xaaaaaaac4de1 - an
# odd address, so the pointer load faults on aarch64 where x86 would not have noticed. The
# distribution loads correctly first (count = 150, as dists.dss declares), so something
# overwrites the pointer in between. No published fork fixes it; the "apple silicon" one only
# swaps macOS headers.
SSB_BASE="${SSB_BASE:-https://clickhouse-public-datasets.s3.amazonaws.com/ssb/original}"

# ssb_load_tables <scale factor> <prefix, e.g. ssb_sf100>
#
# Two things about these files that the `.tbl` name does not suggest: they are ordinary CSV with
# quoted strings rather than the pipe-delimited form dbgen writes, and every row ends in a
# trailing comma, so the reader sees one column more than the table has. The structure is
# therefore taken from the target table with a throwaway column appended to absorb that last
# empty field, which `SELECT * EXCEPT` drops. Reading with an explicit structure also keeps CSV
# inference out of it, which reads a sample and commits.
ssb_load_tables() {
    local sf="$1" p="$2" f struct
    for f in customer part supplier lineorder; do
        [ "$(table_rows "${p}_$f")" = 0 ] || { log "${p}_$f: already loaded"; continue; }
        # arraySort inside the aggregate, not ORDER BY: groupArray takes its input in whatever
        # order the threads deliver it, and a structure with the columns shuffled would read
        # every field into the wrong one.
        struct="$(ch_query "SELECT arrayStringConcat(arrayMap(x -> x.2,
                      arraySort(x -> x.1, groupArray((position, name || ' ' || type)))), ', ')
                  FROM system.columns WHERE database = '$DB' AND table = '${p}_$f'")"
        full_load "${p}_$f" "SELECT * EXCEPT ssb_trailing_field
            FROM s3('$SSB_BASE/$sf/$f.tbl.xz', NOSIGN, CSV, '$struct, ssb_trailing_field String')
            SETTINGS input_format_defaults_for_omitted_fields = 1, input_format_csv_empty_as_default = 1,
                     max_insert_threads = 8"
        log "${p}_$f: $(printf "%'d" "$(table_rows "${p}_$f")") rows"
    done
}

# ssb_load_date <scale factor> <prefix>
# 2,556 rows - seven years of days - and identical at every scale factor. `-T d` is a generator
# path that works, so this one table is still made locally. Note it writes CSV and not the
# pipe-delimited form the name suggests: this fork of dbgen was changed to emit CSV for
# ClickHouse, and reading it with format_csv_delimiter='|' puts the whole line in column one and
# fails with "Date must be in YYYY-MM-DD format".
ssb_load_date() {
    local sf="$1" p="$2" s
    [ "$(table_rows "${p}_date")" = 0 ] || { log "${p}_date: already loaded"; return 0; }
    [ -d ssb-dbgen ] || git clone -q https://github.com/vadimtk/ssb-dbgen.git
    [ -x ssb-dbgen/dbgen ] || (cd ssb-dbgen && make -s CC="${CC:-gcc} -std=gnu17 -fcommon \
        -Wno-error=implicit-function-declaration -Wno-error=implicit-int \
        -Wno-error=int-conversion -Wno-error=incompatible-pointer-types" >/dev/null)
    [ -f ssb-dbgen/date.tbl ] || (cd ssb-dbgen && ./dbgen -s "$sf" -T d -f -q)
    s="$(create_staging "${p}_date")"
    ch --input_format_csv_empty_as_default 1 --input_format_defaults_for_omitted_fields 1 \
       --query "INSERT INTO \`$DB\`.\`$s\` FORMAT CSV" < ssb-dbgen/date.tbl
    replace_from_staging "${p}_date" "$s"
    log "${p}_date: $(table_rows "${p}_date") rows"
}

# ssb_build_flat <prefix>
# The denormalised table: every dimension joined into the fact table, which is the ClickHouse
# way of not doing the joins thirteen times.
ssb_build_flat() {
    local p="$1"
    [ "$(table_rows "${p}_lineorder_flat")" = 0 ] || { log "${p}_lineorder_flat: already built"; return 0; }
    log "building ${p}_lineorder_flat"
    full_load "${p}_lineorder_flat" "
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
    FROM \`$DB\`.${p}_lineorder AS l
    INNER JOIN \`$DB\`.${p}_customer AS c ON c.C_CUSTKEY = l.LO_CUSTKEY
    INNER JOIN \`$DB\`.${p}_supplier AS s ON s.S_SUPPKEY = l.LO_SUPPKEY
    INNER JOIN \`$DB\`.${p}_part AS p ON p.P_PARTKEY = l.LO_PARTKEY
    INNER JOIN \`$DB\`.${p}_date AS d ON d.D_DATEKEY = l.LO_ORDERDATE
    SETTINGS max_memory_usage = 60000000000, max_insert_threads = 8"
    log "${p}_lineorder_flat: $(printf "%'d" "$(table_rows "${p}_lineorder_flat")") rows"
}

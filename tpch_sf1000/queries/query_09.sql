-- TPC-H query 9
SELECT
    tpch_sf1000_nation,
    o_year,
    sum(amount) AS sum_profit
FROM (
    SELECT
        n_name AS tpch_sf1000_nation,
        extract(year FROM o_orderdate) AS o_year,
        l_extendedprice * (1 - l_discount) - ps_supplycost * l_quantity AS amount
    FROM tpch_sf1000_part, tpch_sf1000_supplier, tpch_sf1000_lineitem, tpch_sf1000_partsupp, tpch_sf1000_orders, tpch_sf1000_nation
    WHERE (s_suppkey = l_suppkey)
        AND (ps_suppkey = l_suppkey)
        AND (ps_partkey = l_partkey)
        AND (p_partkey = l_partkey)
        AND (o_orderkey = l_orderkey)
        AND (s_nationkey = n_nationkey)
        AND (p_name LIKE '%green%')
) AS profit
GROUP BY
    tpch_sf1000_nation,
    o_year
ORDER BY
    tpch_sf1000_nation,
    o_year DESC;

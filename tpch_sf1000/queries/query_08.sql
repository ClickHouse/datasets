-- TPC-H query 8
SELECT
    o_year,
    sum(CASE
        WHEN tpch_sf1000_nation = 'BRAZIL' THEN volume
        ELSE 0
    END) / sum(volume) AS mkt_share
FROM (
    SELECT
        extract(year FROM o_orderdate) AS o_year,
        l_extendedprice * (1 - l_discount) AS volume,
        n2.n_name AS tpch_sf1000_nation
    FROM tpch_sf1000_part, tpch_sf1000_supplier, tpch_sf1000_lineitem, tpch_sf1000_orders, tpch_sf1000_customer, tpch_sf1000_nation AS n1, tpch_sf1000_nation AS n2, tpch_sf1000_region
    WHERE (p_partkey = l_partkey)
        AND (s_suppkey = l_suppkey)
        AND (l_orderkey = o_orderkey)
        AND (o_custkey = c_custkey)
        AND (c_nationkey = n1.n_nationkey)
        AND (n1.n_regionkey = r_regionkey)
        AND (r_name = 'AMERICA')
        AND (s_nationkey = n2.n_nationkey)
        AND (o_orderdate BETWEEN date '1995-01-01' AND date '1996-12-31')
        AND (p_type = 'ECONOMY ANODIZED STEEL')
) AS all_nations
GROUP BY o_year
ORDER BY o_year;

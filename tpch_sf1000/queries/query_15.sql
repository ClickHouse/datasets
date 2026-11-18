-- TPC-H query 15
--
-- The specification writes this as CREATE VIEW, a SELECT against it and DROP VIEW. The view is
-- a common table expression here instead, which is the same query in one statement: a request
-- runs one statement, and the middle of the three is the only one that answers anything.
WITH revenue0 AS
(
    SELECT
            l_suppkey AS supplier_no,
            sum(l_extendedprice * (1 - l_discount)) AS total_revenue
        FROM tpch_sf1000_lineitem
        WHERE (l_shipdate >= date '1996-01-01')
            AND (l_shipdate < date '1996-01-01' + INTERVAL 3 MONTH)
        GROUP BY l_suppkey
)
SELECT
    s_suppkey,
    s_name,
    s_address,
    s_phone,
    total_revenue
FROM tpch_sf1000_supplier, revenue0
WHERE (s_suppkey = supplier_no)
    AND (total_revenue = (
        SELECT max(total_revenue)
        FROM revenue0
    ))
ORDER BY s_suppkey;

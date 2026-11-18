-- TPC-DS query 32
SELECT sum(cs_ext_discount_amt) AS "excess discount amount"
FROM tpcds_sf1000_catalog_sales, tpcds_sf1000_item, tpcds_sf1000_date_dim
WHERE (i_manufact_id = 977)
    AND (i_item_sk = cs_item_sk)
    AND (d_date BETWEEN '2000-01-27' AND (CAST('2000-01-27' AS date) + INTERVAL 90 DAY))
    AND (d_date_sk = cs_sold_date_sk)
    AND (cs_ext_discount_amt > (
        SELECT 1.3 * avg(cs_ext_discount_amt)
        FROM tpcds_sf1000_catalog_sales, tpcds_sf1000_date_dim
        WHERE (cs_item_sk = i_item_sk)
            AND (d_date BETWEEN '2000-01-27' AND (CAST('2000-01-27' AS date) + INTERVAL 90 DAY))
            AND (d_date_sk = cs_sold_date_sk)
    ))
LIMIT 1000;

-- TPC-DS query 55
SELECT
    i_brand_id AS brand_id,
    i_brand AS brand,
    sum(ss_ext_sales_price) AS ext_price
FROM tpcds_sf1000_date_dim, tpcds_sf1000_store_sales, tpcds_sf1000_item
WHERE (d_date_sk = ss_sold_date_sk)
    AND (ss_item_sk = i_item_sk)
    AND (i_manager_id = 28)
    AND (d_moy = 11)
    AND (d_year = 1999)
GROUP BY i_brand, i_brand_id
ORDER BY ext_price DESC, i_brand_id
LIMIT 1000;

-- TPC-DS query 52
SELECT
    dt.d_year,
    tpcds_sf1000_item.i_brand_id AS brand_id,
    tpcds_sf1000_item.i_brand AS brand,
    sum(ss_ext_sales_price) AS ext_price
FROM tpcds_sf1000_date_dim AS dt, tpcds_sf1000_store_sales, tpcds_sf1000_item
WHERE (dt.d_date_sk = tpcds_sf1000_store_sales.ss_sold_date_sk)
    AND (tpcds_sf1000_store_sales.ss_item_sk = tpcds_sf1000_item.i_item_sk)
    AND (tpcds_sf1000_item.i_manager_id = 1)
    AND (dt.d_moy = 11)
    AND (dt.d_year = 2000)
GROUP BY
    dt.d_year,
    tpcds_sf1000_item.i_brand,
    tpcds_sf1000_item.i_brand_id
ORDER BY
    dt.d_year,
    ext_price DESC,
    brand_id
LIMIT 1000;

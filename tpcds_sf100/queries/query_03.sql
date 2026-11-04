-- TPC-DS query 3
SELECT
    dt.d_year,
    tpcds_sf100_item.i_brand_id AS brand_id,
    tpcds_sf100_item.i_brand AS brand,
    sum(ss_ext_sales_price) AS sum_agg
FROM tpcds_sf100_date_dim AS dt, tpcds_sf100_store_sales, tpcds_sf100_item
WHERE (dt.d_date_sk = tpcds_sf100_store_sales.ss_sold_date_sk) AND (tpcds_sf100_store_sales.ss_item_sk = tpcds_sf100_item.i_item_sk) AND (tpcds_sf100_item.i_manufact_id = 128) AND (dt.d_moy = 11)
GROUP BY
    dt.d_year,
    tpcds_sf100_item.i_brand,
    tpcds_sf100_item.i_brand_id
ORDER BY
    dt.d_year,
    sum_agg DESC,
    brand_id
LIMIT 1000;

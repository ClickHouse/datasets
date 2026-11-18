-- TPC-DS query 90
SELECT CAST(amc AS DECIMAL(15, 4)) / CAST(pmc AS DECIMAL(15, 4)) AS am_pm_ratio
FROM
(
    SELECT count(*) AS amc
    FROM tpcds_sf1000_web_sales, tpcds_sf1000_household_demographics, tpcds_sf1000_time_dim, tpcds_sf1000_web_page
    WHERE (ws_sold_time_sk = tpcds_sf1000_time_dim.t_time_sk)
        AND (ws_ship_hdemo_sk = tpcds_sf1000_household_demographics.hd_demo_sk)
        AND (ws_web_page_sk = tpcds_sf1000_web_page.wp_web_page_sk)
        AND (tpcds_sf1000_time_dim.t_hour BETWEEN 8 AND 8 + 1)
        AND (tpcds_sf1000_household_demographics.hd_dep_count = 6)
        AND (tpcds_sf1000_web_page.wp_char_count BETWEEN 5000 AND 5200)
) AS at,
(
    SELECT count(*) AS pmc
    FROM tpcds_sf1000_web_sales, tpcds_sf1000_household_demographics, tpcds_sf1000_time_dim, tpcds_sf1000_web_page
    WHERE (ws_sold_time_sk = tpcds_sf1000_time_dim.t_time_sk)
        AND (ws_ship_hdemo_sk = tpcds_sf1000_household_demographics.hd_demo_sk)
        AND (ws_web_page_sk = tpcds_sf1000_web_page.wp_web_page_sk)
        AND (tpcds_sf1000_time_dim.t_hour BETWEEN 19 AND 19 + 1)
        AND (tpcds_sf1000_household_demographics.hd_dep_count = 6)
        AND (tpcds_sf1000_web_page.wp_char_count BETWEEN 5000 AND 5200)
) AS pt
ORDER BY am_pm_ratio
LIMIT 1000;

-- TPC-DS query 88
SELECT *
FROM
(
    SELECT count(*) AS h8_30_to_9
    FROM tpcds_sf1000_store_sales, tpcds_sf1000_household_demographics, tpcds_sf1000_time_dim, tpcds_sf1000_store
    WHERE (ss_sold_time_sk = tpcds_sf1000_time_dim.t_time_sk)
        AND (ss_hdemo_sk = tpcds_sf1000_household_demographics.hd_demo_sk)
        AND (ss_store_sk = s_store_sk)
        AND (tpcds_sf1000_time_dim.t_hour = 8)
        AND (tpcds_sf1000_time_dim.t_minute >= 30)
        AND (
            ((tpcds_sf1000_household_demographics.hd_dep_count = 4) AND (tpcds_sf1000_household_demographics.hd_vehicle_count <= (4 + 2)))
            OR ((tpcds_sf1000_household_demographics.hd_dep_count = 2) AND (tpcds_sf1000_household_demographics.hd_vehicle_count <= (2 + 2)))
            OR ((tpcds_sf1000_household_demographics.hd_dep_count = 0) AND (tpcds_sf1000_household_demographics.hd_vehicle_count <= (0 + 2)))
        )
        AND (tpcds_sf1000_store.s_store_name = 'ese')
) AS s1,
(
    SELECT count(*) AS h9_to_9_30
    FROM tpcds_sf1000_store_sales, tpcds_sf1000_household_demographics, tpcds_sf1000_time_dim, tpcds_sf1000_store
    WHERE (ss_sold_time_sk = tpcds_sf1000_time_dim.t_time_sk)
        AND (ss_hdemo_sk = tpcds_sf1000_household_demographics.hd_demo_sk)
        AND (ss_store_sk = s_store_sk)
        AND (tpcds_sf1000_time_dim.t_hour = 9)
        AND (tpcds_sf1000_time_dim.t_minute < 30)
        AND (
            ((tpcds_sf1000_household_demographics.hd_dep_count = 4) AND (tpcds_sf1000_household_demographics.hd_vehicle_count <= (4 + 2)))
            OR ((tpcds_sf1000_household_demographics.hd_dep_count = 2) AND (tpcds_sf1000_household_demographics.hd_vehicle_count <= (2 + 2)))
            OR ((tpcds_sf1000_household_demographics.hd_dep_count = 0) AND (tpcds_sf1000_household_demographics.hd_vehicle_count <= (0 + 2)))
        )
        AND (tpcds_sf1000_store.s_store_name = 'ese')
) AS s2,
(
    SELECT count(*) AS h9_30_to_10
    FROM tpcds_sf1000_store_sales, tpcds_sf1000_household_demographics, tpcds_sf1000_time_dim, tpcds_sf1000_store
    WHERE (ss_sold_time_sk = tpcds_sf1000_time_dim.t_time_sk)
        AND (ss_hdemo_sk = tpcds_sf1000_household_demographics.hd_demo_sk)
        AND (ss_store_sk = s_store_sk)
        AND (tpcds_sf1000_time_dim.t_hour = 9)
        AND (tpcds_sf1000_time_dim.t_minute >= 30)
        AND (
            ((tpcds_sf1000_household_demographics.hd_dep_count = 4) AND (tpcds_sf1000_household_demographics.hd_vehicle_count <= (4 + 2)))
            OR ((tpcds_sf1000_household_demographics.hd_dep_count = 2) AND (tpcds_sf1000_household_demographics.hd_vehicle_count <= (2 + 2)))
            OR ((tpcds_sf1000_household_demographics.hd_dep_count = 0) AND (tpcds_sf1000_household_demographics.hd_vehicle_count <= (0 + 2)))
        )
        AND (tpcds_sf1000_store.s_store_name = 'ese')
) AS s3,
(
    SELECT count(*) AS h10_to_10_30
    FROM tpcds_sf1000_store_sales, tpcds_sf1000_household_demographics, tpcds_sf1000_time_dim, tpcds_sf1000_store
    WHERE (ss_sold_time_sk = tpcds_sf1000_time_dim.t_time_sk)
        AND (ss_hdemo_sk = tpcds_sf1000_household_demographics.hd_demo_sk)
        AND (ss_store_sk = s_store_sk)
        AND (tpcds_sf1000_time_dim.t_hour = 10)
        AND (tpcds_sf1000_time_dim.t_minute < 30)
        AND (
            ((tpcds_sf1000_household_demographics.hd_dep_count = 4) AND (tpcds_sf1000_household_demographics.hd_vehicle_count <= (4 + 2)))
            OR ((tpcds_sf1000_household_demographics.hd_dep_count = 2) AND (tpcds_sf1000_household_demographics.hd_vehicle_count <= (2 + 2)))
            OR ((tpcds_sf1000_household_demographics.hd_dep_count = 0) AND (tpcds_sf1000_household_demographics.hd_vehicle_count <= (0 + 2)))
        )
        AND (tpcds_sf1000_store.s_store_name = 'ese')
) AS s4,
(
    SELECT count(*) AS h10_30_to_11
    FROM tpcds_sf1000_store_sales, tpcds_sf1000_household_demographics, tpcds_sf1000_time_dim, tpcds_sf1000_store
    WHERE (ss_sold_time_sk = tpcds_sf1000_time_dim.t_time_sk)
        AND (ss_hdemo_sk = tpcds_sf1000_household_demographics.hd_demo_sk)
        AND (ss_store_sk = s_store_sk)
        AND (tpcds_sf1000_time_dim.t_hour = 10)
        AND (tpcds_sf1000_time_dim.t_minute >= 30)
        AND (
            ((tpcds_sf1000_household_demographics.hd_dep_count = 4) AND (tpcds_sf1000_household_demographics.hd_vehicle_count <= (4 + 2)))
            OR ((tpcds_sf1000_household_demographics.hd_dep_count = 2) AND (tpcds_sf1000_household_demographics.hd_vehicle_count <= (2 + 2)))
            OR ((tpcds_sf1000_household_demographics.hd_dep_count = 0) AND (tpcds_sf1000_household_demographics.hd_vehicle_count <= (0 + 2)))
        )
        AND (tpcds_sf1000_store.s_store_name = 'ese')
) AS s5,
(
    SELECT count(*) AS h11_to_11_30
    FROM tpcds_sf1000_store_sales, tpcds_sf1000_household_demographics, tpcds_sf1000_time_dim, tpcds_sf1000_store
    WHERE (ss_sold_time_sk = tpcds_sf1000_time_dim.t_time_sk)
        AND (ss_hdemo_sk = tpcds_sf1000_household_demographics.hd_demo_sk)
        AND (ss_store_sk = s_store_sk)
        AND (tpcds_sf1000_time_dim.t_hour = 11)
        AND (tpcds_sf1000_time_dim.t_minute < 30)
        AND (
            ((tpcds_sf1000_household_demographics.hd_dep_count = 4) AND (tpcds_sf1000_household_demographics.hd_vehicle_count <= (4 + 2)))
            OR ((tpcds_sf1000_household_demographics.hd_dep_count = 2) AND (tpcds_sf1000_household_demographics.hd_vehicle_count <= (2 + 2)))
            OR ((tpcds_sf1000_household_demographics.hd_dep_count = 0) AND (tpcds_sf1000_household_demographics.hd_vehicle_count <= (0 + 2)))
        )
        AND (tpcds_sf1000_store.s_store_name = 'ese')
) AS s6,
(
    SELECT count(*) AS h11_30_to_12
    FROM tpcds_sf1000_store_sales, tpcds_sf1000_household_demographics, tpcds_sf1000_time_dim, tpcds_sf1000_store
    WHERE (ss_sold_time_sk = tpcds_sf1000_time_dim.t_time_sk)
        AND (ss_hdemo_sk = tpcds_sf1000_household_demographics.hd_demo_sk)
        AND (ss_store_sk = s_store_sk)
        AND (tpcds_sf1000_time_dim.t_hour = 11)
        AND (tpcds_sf1000_time_dim.t_minute >= 30)
        AND (
            ((tpcds_sf1000_household_demographics.hd_dep_count = 4) AND (tpcds_sf1000_household_demographics.hd_vehicle_count <= (4 + 2)))
            OR ((tpcds_sf1000_household_demographics.hd_dep_count = 2) AND (tpcds_sf1000_household_demographics.hd_vehicle_count <= (2 + 2)))
            OR ((tpcds_sf1000_household_demographics.hd_dep_count = 0) AND (tpcds_sf1000_household_demographics.hd_vehicle_count <= (0 + 2)))
        )
        AND (tpcds_sf1000_store.s_store_name = 'ese')
) AS s7,
(
    SELECT count(*) AS h12_to_12_30
    FROM tpcds_sf1000_store_sales, tpcds_sf1000_household_demographics, tpcds_sf1000_time_dim, tpcds_sf1000_store
    WHERE (ss_sold_time_sk = tpcds_sf1000_time_dim.t_time_sk)
        AND (ss_hdemo_sk = tpcds_sf1000_household_demographics.hd_demo_sk)
        AND (ss_store_sk = s_store_sk)
        AND (tpcds_sf1000_time_dim.t_hour = 12)
        AND (tpcds_sf1000_time_dim.t_minute < 30)
        AND (
            ((tpcds_sf1000_household_demographics.hd_dep_count = 4) AND (tpcds_sf1000_household_demographics.hd_vehicle_count <= (4 + 2)))
            OR ((tpcds_sf1000_household_demographics.hd_dep_count = 2) AND (tpcds_sf1000_household_demographics.hd_vehicle_count <= (2 + 2)))
            OR ((tpcds_sf1000_household_demographics.hd_dep_count = 0) AND (tpcds_sf1000_household_demographics.hd_vehicle_count <= (0 + 2)))
        )
        AND (tpcds_sf1000_store.s_store_name = 'ese')
) AS s8;

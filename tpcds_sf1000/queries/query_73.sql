-- TPC-DS query 73
SELECT
    c_last_name,
    c_first_name,
    c_salutation,
    c_preferred_cust_flag,
    ss_ticket_number,
    cnt
FROM
(
    SELECT
        ss_ticket_number,
        ss_customer_sk,
        count(*) AS cnt
    FROM tpcds_sf1000_store_sales, tpcds_sf1000_date_dim, tpcds_sf1000_store, tpcds_sf1000_household_demographics
    WHERE (tpcds_sf1000_store_sales.ss_sold_date_sk = tpcds_sf1000_date_dim.d_date_sk)
        AND (tpcds_sf1000_store_sales.ss_store_sk = tpcds_sf1000_store.s_store_sk)
        AND (tpcds_sf1000_store_sales.ss_hdemo_sk = tpcds_sf1000_household_demographics.hd_demo_sk)
        AND ((tpcds_sf1000_date_dim.d_dom >= 1) AND (tpcds_sf1000_date_dim.d_dom <= 2))
        AND ((tpcds_sf1000_household_demographics.hd_buy_potential = '>10000') OR (tpcds_sf1000_household_demographics.hd_buy_potential = 'Unknown'))
        AND (tpcds_sf1000_household_demographics.hd_vehicle_count > 0)
        AND (multiIf(tpcds_sf1000_household_demographics.hd_vehicle_count > 0, tpcds_sf1000_household_demographics.hd_dep_count / tpcds_sf1000_household_demographics.hd_vehicle_count, NULL) > 1)
        AND (tpcds_sf1000_date_dim.d_year IN (1999, 1999 + 1, 1999 + 2))
        AND (tpcds_sf1000_store.s_county IN ('Williamson County', 'Franklin Parish', 'Bronx County', 'Orange County'))
    GROUP BY
        ss_ticket_number,
        ss_customer_sk
) AS dj, tpcds_sf1000_customer
WHERE (ss_customer_sk = c_customer_sk)
    AND ((cnt >= 1) AND (cnt <= 5))
ORDER BY
    cnt DESC,
    c_last_name;

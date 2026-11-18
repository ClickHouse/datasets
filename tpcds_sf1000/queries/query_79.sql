-- TPC-DS query 79
SELECT
    c_last_name,
    c_first_name,
    substr(s_city, 1, 30),
    ss_ticket_number,
    amt,
    profit
FROM
(
    SELECT
        ss_ticket_number,
        ss_customer_sk,
        tpcds_sf1000_store.s_city,
        sum(ss_coupon_amt) AS amt,
        sum(ss_net_profit) AS profit
    FROM tpcds_sf1000_store_sales, tpcds_sf1000_date_dim, tpcds_sf1000_store, tpcds_sf1000_household_demographics
    WHERE (tpcds_sf1000_store_sales.ss_sold_date_sk = tpcds_sf1000_date_dim.d_date_sk)
        AND (tpcds_sf1000_store_sales.ss_store_sk = tpcds_sf1000_store.s_store_sk)
        AND (tpcds_sf1000_store_sales.ss_hdemo_sk = tpcds_sf1000_household_demographics.hd_demo_sk)
        AND ((tpcds_sf1000_household_demographics.hd_dep_count = 6) OR (tpcds_sf1000_household_demographics.hd_vehicle_count > 2))
        AND (tpcds_sf1000_date_dim.d_dow = 1)
        AND (tpcds_sf1000_date_dim.d_year IN (1999, 1999 + 1, 1999 + 2))
        AND ((tpcds_sf1000_store.s_number_employees >= 200) AND (tpcds_sf1000_store.s_number_employees <= 295))
    GROUP BY
        ss_ticket_number,
        ss_customer_sk,
        ss_addr_sk,
        tpcds_sf1000_store.s_city
) AS ms, tpcds_sf1000_customer
WHERE (ss_customer_sk = c_customer_sk)
ORDER BY
    c_last_name,
    c_first_name,
    substr(s_city, 1, 30),
    profit
LIMIT 1000;

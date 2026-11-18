-- TPC-DS query 34
-- The generator's answer expects the default NULL LAST ordering to be switched to NULL FIRST on DESC
-- This is not required by SQL standard, so we deem ordering in our output correct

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
        AND ((tpcds_sf1000_date_dim.d_dom BETWEEN 1 AND 3) OR (tpcds_sf1000_date_dim.d_dom BETWEEN 25 AND 28))
        AND ((tpcds_sf1000_household_demographics.hd_buy_potential = '>10000') OR (tpcds_sf1000_household_demographics.hd_buy_potential = 'Unknown'))
        AND (tpcds_sf1000_household_demographics.hd_vehicle_count > 0)
        AND ((CASE WHEN tpcds_sf1000_household_demographics.hd_vehicle_count > 0 THEN (tpcds_sf1000_household_demographics.hd_dep_count) / tpcds_sf1000_household_demographics.hd_vehicle_count ELSE NULL END) > 1.2)
        AND (tpcds_sf1000_date_dim.d_year IN (1999, 1999 + 1, 1999 + 2))
        AND (tpcds_sf1000_store.s_county IN ('Williamson County', 'Williamson County', 'Williamson County', 'Williamson County', 'Williamson County', 'Williamson County', 'Williamson County', 'Williamson County'))
    GROUP BY ss_ticket_number, ss_customer_sk
) AS dn, tpcds_sf1000_customer
WHERE (ss_customer_sk = c_customer_sk)
    AND (cnt BETWEEN 15 AND 20)
ORDER BY c_last_name, c_first_name, c_salutation, c_preferred_cust_flag DESC, ss_ticket_number;

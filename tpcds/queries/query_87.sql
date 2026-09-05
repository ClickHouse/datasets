-- TPC-DS query 87
SELECT count(*)
FROM
(
    SELECT DISTINCT
        c_last_name,
        c_first_name,
        d_date
    FROM tpcds_store_sales, tpcds_date_dim, tpcds_customer
    WHERE (tpcds_store_sales.ss_sold_date_sk = tpcds_date_dim.d_date_sk)
        AND (tpcds_store_sales.ss_customer_sk = tpcds_customer.c_customer_sk)
        AND ((d_month_seq >= 1200) AND (d_month_seq <= (1200 + 11)))
    EXCEPT
    SELECT DISTINCT
        c_last_name,
        c_first_name,
        d_date
    FROM tpcds_catalog_sales, tpcds_date_dim, tpcds_customer
    WHERE (tpcds_catalog_sales.cs_sold_date_sk = tpcds_date_dim.d_date_sk)
        AND (tpcds_catalog_sales.cs_bill_customer_sk = tpcds_customer.c_customer_sk)
        AND ((d_month_seq >= 1200) AND (d_month_seq <= (1200 + 11)))
    EXCEPT
    SELECT DISTINCT
        c_last_name,
        c_first_name,
        d_date
    FROM tpcds_web_sales, tpcds_date_dim, tpcds_customer
    WHERE (tpcds_web_sales.ws_sold_date_sk = tpcds_date_dim.d_date_sk)
        AND (tpcds_web_sales.ws_bill_customer_sk = tpcds_customer.c_customer_sk)
        AND ((d_month_seq >= 1200) AND (d_month_seq <= (1200 + 11)))
) AS cool_cust;

# The coffee shop benchmark data, published as Iceberg tables in the ClickHouse public bucket.
# https://github.com/ClickHouse/ClickBench/tree/main/versions uses it as its `coffeeshop` dataset.
COFFEESHOP_BUCKET="https://clickhouse-datasets.s3.amazonaws.com/coffeeshop"

# coffeeshop_load <target table> <iceberg table> <select list>
coffeeshop_load() {
    local t="$1" src="$2" sel="$3"
    full_load "$t" "SELECT $sel FROM icebergS3('$COFFEESHOP_BUCKET/$src/', NOSIGN)
                    SETTINGS max_insert_threads = 16, max_download_threads = 16"
    log "$t: $(table_rows "$t") rows"
}

# Every column is Nullable in the Iceberg schema; the tables are not, so nulls become defaults.
COFFEESHOP_LOCATIONS_SELECT="ifNull(record_id, '') AS record_id, ifNull(location_id, '') AS location_id,
    ifNull(city, '') AS city, ifNull(state, '') AS state, ifNull(country, '') AS country, ifNull(region, '') AS region"

COFFEESHOP_PRODUCTS_SELECT="ifNull(record_id, '') AS record_id, ifNull(product_id, '') AS product_id,
    ifNull(name, '') AS name, ifNull(category, '') AS category, ifNull(subcategory, '') AS subcategory,
    ifNull(standard_cost, 0) AS standard_cost, ifNull(standard_price, 0) AS standard_price,
    toDate(ifNull(from_date, toDate32(0))) AS from_date, toDate(ifNull(to_date, toDate32(0))) AS to_date"

COFFEESHOP_SALES_SELECT="ifNull(order_id, '') AS order_id, ifNull(order_line_id, '') AS order_line_id,
    toDate(ifNull(order_date, toDate32(0))) AS order_date, ifNull(time_of_day, '') AS time_of_day,
    ifNull(season, '') AS season, ifNull(month, 0) AS month, ifNull(location_id, '') AS location_id,
    ifNull(region, '') AS region, ifNull(product_name, '') AS product_name, ifNull(quantity, 0) AS quantity,
    ifNull(sales_amount, 0) AS sales_amount, ifNull(discount_percentage, 0) AS discount_percentage,
    ifNull(product_id, '') AS product_id"

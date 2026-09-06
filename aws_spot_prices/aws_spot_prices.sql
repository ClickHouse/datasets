-- AWS EC2 spot price history for every instance type in every availability zone of every region, since 2024.
ATTACH TABLE datasets.aws_spot_prices UUID '750cc774-0c23-52c5-9039-20183b1f8821'
(
    region LowCardinality(String),
    az FixedString(1),
    type LowCardinality(String),
    product LowCardinality(String),
    price Decimal64(6),
    time DateTime,
    date Date DEFAULT toDate(time)
)
ENGINE = ReplacingMergeTree
ORDER BY (region, type, product, date, az, time, price)
SETTINGS disk = 'datasets', min_bytes_for_wide_part = 1073741824, refresh_parts_interval = 60;

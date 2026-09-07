-- Cisco Umbrella Popularity List: the top 1 million domains by DNS query volume, daily since 2017.
ATTACH TABLE datasets.cisco_umbrella UUID '5d057e27-ea4d-546f-a130-edfb48ceaa7f'
(
    date Date,
    rank UInt32,
    domain LowCardinality(String)
)
ENGINE = MergeTree
ORDER BY (domain, date)
SETTINGS disk = 'datasets', min_bytes_for_wide_part = 1073741824, refresh_parts_interval = 300;

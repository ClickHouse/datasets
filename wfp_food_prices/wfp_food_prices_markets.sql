-- Every market WFP monitors or has monitored, with its location.
--
-- 11,570 markets, of which about 5,000 have prices in wfp_food_prices; the rest are in WFP's
-- register without published prices. Some entries are not places but aggregates - 'National
-- Average', a region's name - which is how WFP files its own averages; 41 have no coordinates.
--
-- World Food Programme, via the Humanitarian Data Exchange. CC BY 3.0 IGO.
ATTACH TABLE datasets.wfp_food_prices_markets UUID '5f58c14b-843b-50a0-ae30-b5ed1781a90b'
(
    market_id UInt32,
    market String,
    country_iso3 LowCardinality(String),
    admin1 LowCardinality(String),
    admin2 String,
    latitude Nullable(Float64),
    longitude Nullable(Float64)
)
ENGINE = MergeTree
ORDER BY market_id
SETTINGS disk = 'datasets', refresh_parts_interval = 86400;

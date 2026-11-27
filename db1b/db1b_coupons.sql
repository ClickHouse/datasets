-- One row per flight segment of every sampled ticket: the airports, the carriers and the fare
-- class of each coupon.
--
-- A coupon is one take-off and landing. This is the level at which operating and marketing
-- carriers part ways - a Delta ticket on a SkyWest-operated flight shows `tk_carrier = 'DL'`,
-- `op_carrier = 'OO'` - and where fare class lives (`fare_class`: X restricted coach, Y
-- unrestricted coach, D/C business, G/F first). It carries no money; fares are on
-- db1b_tickets and db1b_markets. Join on itin_id or mkt_id.
--
--     SELECT tk_carrier, op_carrier, sum(passengers) * 10 AS est_passenger_segments
--     FROM datasets.db1b_coupons
--     WHERE year = 2024 AND tk_carrier != op_carrier
--     GROUP BY ALL ORDER BY est_passenger_segments DESC LIMIT 20
--
-- `trip_break = 'X'` marks the coupon after which the traveller stops over (the far end of a
-- round trip); a market ends at every break. `fare_class` is defined by each carrier and BTS
-- itself does not recommend it for analysis; empty values belong to non-reporting carriers'
-- coupons (`coupon_type = 'D'`).
--
-- US Department of Transportation, Bureau of Transportation Statistics. Public domain.
ATTACH TABLE datasets.db1b_coupons UUID 'fdd0c079-7b40-5ad7-9e11-b6b05e39bd5b'
(
    year UInt16,
    quarter UInt8,
    itin_id UInt64,
    mkt_id UInt64,
    seq_num UInt8 COMMENT 'Position of the coupon in the itinerary, from 1',
    coupons UInt8 COMMENT 'Coupons on the itinerary',
    origin LowCardinality(String),
    origin_airport_id UInt32,
    origin_airport_seq_id UInt32,
    origin_city_market_id UInt32,
    origin_country LowCardinality(String),
    origin_state_fips LowCardinality(String),
    origin_state LowCardinality(String),
    origin_state_name LowCardinality(String),
    origin_wac UInt16,
    dest LowCardinality(String),
    dest_airport_id UInt32,
    dest_airport_seq_id UInt32,
    dest_city_market_id UInt32,
    dest_country LowCardinality(String),
    dest_state_fips LowCardinality(String),
    dest_state LowCardinality(String),
    dest_state_name LowCardinality(String),
    dest_wac UInt16,
    trip_break LowCardinality(String) COMMENT 'X directional O&D break, Y domestic portion of an international O&D, Z online portion of a directional O&D, empty for none',
    coupon_type LowCardinality(String) COMMENT 'A US carrier between US points, B US-foreign, C foreign points, D non-reporting carrier or surface, E-G foreign carriers',
    tk_carrier LowCardinality(String) COMMENT 'Ticketing (marketing) carrier',
    op_carrier LowCardinality(String) COMMENT 'Operating carrier',
    rp_carrier LowCardinality(String) COMMENT 'Reporting carrier',
    passengers UInt32,
    fare_class LowCardinality(String) COMMENT 'X/Y restricted/unrestricted coach, D/C business, G/F first, U unknown, - ground; defined by each carrier',
    distance UInt32 COMMENT 'Segment distance, miles',
    distance_group UInt8,
    gateway Bool COMMENT 'The segment crosses a US border gateway',
    itin_geo_type UInt8 COMMENT '0 international, 1 non-contiguous domestic, 2 contiguous domestic',
    coupon_geo_type UInt8 COMMENT '0 international, 1 non-contiguous domestic, 2 contiguous domestic'
)
ENGINE = MergeTree
ORDER BY (year, quarter, origin, dest, itin_id, seq_num)
SETTINGS disk = 'datasets', refresh_parts_interval = 86400;

-- One row per directional trip within an itinerary - the unit route fares are measured in.
--
-- A market is an origin-to-destination trip without a stopover: a round trip from Boston to
-- Denver is two markets, BOS-DEN and DEN-BOS, each with its own share of the fare (`mkt_fare`,
-- which BTS prorates from the ticket by distance). Connections do not break a market, so a
-- BOS-ORD-DEN trip is one BOS-DEN market with `mkt_coupons = 2` and the route in
-- `airport_group`. This is the table for "what does it cost to fly from A to B".
--
--     SELECT year, quarter, round(sum(mkt_fare * passengers) / sum(passengers), 2) AS avg_fare,
--            sum(passengers) * 10 AS est_passengers
--     FROM datasets.db1b_markets
--     WHERE origin_city_market_id = 30721 AND dest_city_market_id = 32457  -- Boston, San Francisco
--       AND mkt_fare >= 25 AND NOT bulk_fare
--     GROUP BY year, quarter ORDER BY year, quarter
--
-- Multiply passengers by ten for an estimate of real traffic: the survey is a 10% sample. Use the
-- city market ids rather than airport codes to treat SFO/OAK/SJC or JFK/LGA/EWR as one market.
--
-- US Department of Transportation, Bureau of Transportation Statistics. Public domain.
ATTACH TABLE datasets.db1b_markets UUID 'a1c245b1-78a1-5d99-9496-25df022eacf8'
(
    year UInt16,
    quarter UInt8,
    itin_id UInt64 COMMENT 'Itinerary id; joins db1b_tickets',
    mkt_id UInt64 COMMENT 'Market id; joins db1b_coupons',
    mkt_coupons UInt8 COMMENT 'Flight segments in this market',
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
    airport_group String COMMENT 'Every airport on the market in order, colon-separated',
    wac_group String COMMENT 'World Area Codes of airport_group',
    tk_carrier_change Bool COMMENT 'More than one ticketing carrier in the market',
    tk_carrier_group LowCardinality(String) COMMENT 'Ticketing carrier per segment, colon-separated',
    op_carrier_change Bool COMMENT 'More than one operating carrier in the market',
    op_carrier_group LowCardinality(String) COMMENT 'Operating carrier per segment, colon-separated',
    rp_carrier LowCardinality(String) COMMENT 'Reporting carrier',
    tk_carrier LowCardinality(String) COMMENT 'Ticketing carrier; -- when it changes within the market',
    op_carrier LowCardinality(String) COMMENT 'Operating carrier; -- when it changes within the market',
    bulk_fare Bool,
    passengers UInt32,
    mkt_fare Decimal(18, 2) COMMENT 'Prorated fare per passenger for this market, US dollars',
    mkt_distance UInt32 COMMENT 'Distance of the market including connections, miles',
    mkt_distance_group UInt8,
    mkt_miles_flown UInt32,
    nonstop_miles UInt32 COMMENT 'Great-circle distance origin to destination',
    itin_geo_type UInt8,
    mkt_geo_type UInt8
)
ENGINE = MergeTree
ORDER BY (year, quarter, origin, dest, itin_id, mkt_id)
SETTINGS disk = 'datasets', refresh_parts_interval = 86400;

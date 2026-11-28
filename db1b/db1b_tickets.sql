-- One row per itinerary in the 10% ticket sample: who flew from where, on how many coupons, for
-- what fare.
--
-- DB1B is a 10% random sample of every airline ticket for travel on a US carrier, as reported to
-- the Department of Transportation each quarter. A ticket row is the whole itinerary - origin,
-- number of coupons (flight segments), whether it was a round trip, and the total fare paid by
-- each of `passengers` identical travellers on it. Join db1b_markets on itin_id for the
-- directional trips it breaks into, and db1b_coupons for the individual segments.
--
--     SELECT year, round(sum(itin_fare * passengers) / sum(passengers), 2) AS avg_fare
--     FROM datasets.db1b_tickets
--     WHERE dollar_cred AND NOT bulk_fare AND itin_fare BETWEEN 25 AND 5000
--     GROUP BY year ORDER BY year
--
-- **Filter before averaging.** `dollar_cred = false` marks fares the reporting carrier itself
-- considers not credible, `bulk_fare` marks package and consolidator fares whose price is not a
-- ticket price, and $0 fares are frequent-flyer awards. BTS's own average-fare release excludes
-- all of them, plus fares under $25 per direction.
--
-- `itin_fare` is the fare for one passenger, not for the row; weight by `passengers`. A row with
-- passengers = 3 is three people on the same itinerary at the same fare, not three tickets'
-- worth of money.
--
-- US Department of Transportation, Bureau of Transportation Statistics. Public domain.
ATTACH TABLE datasets.db1b_tickets UUID '485a332e-e224-5ae6-a47e-347c4e57c6f7'
(
    year UInt16,
    quarter UInt8,
    itin_id UInt64 COMMENT 'Itinerary id; joins db1b_markets and db1b_coupons',
    coupons UInt8 COMMENT 'Number of flight segments on the itinerary',
    origin LowCardinality(String) COMMENT 'IATA code of the first airport',
    origin_airport_id UInt32 COMMENT 'BTS airport id, stable across code changes',
    origin_airport_seq_id UInt32 COMMENT 'BTS airport id plus a version for the airport attributes',
    origin_city_market_id UInt32 COMMENT 'BTS city market: airports serving one metro area share it',
    origin_country LowCardinality(String),
    origin_state_fips LowCardinality(String),
    origin_state LowCardinality(String),
    origin_state_name LowCardinality(String),
    origin_wac UInt16 COMMENT 'World Area Code',
    round_trip Bool,
    online Bool COMMENT 'Every segment flown by the same ticketing carrier',
    dollar_cred Bool COMMENT 'The reporting carrier considers the fare credible',
    fare_per_mile Decimal(18, 4) COMMENT 'itin_fare / miles_flown, as published',
    rp_carrier LowCardinality(String) COMMENT 'Reporting carrier',
    passengers UInt32 COMMENT 'Passengers travelling on this identical itinerary and fare',
    itin_fare Decimal(18, 2) COMMENT 'Fare per passenger in US dollars, taxes excluded',
    bulk_fare Bool COMMENT 'A package or consolidator fare, not a ticket price',
    distance UInt32 COMMENT 'Non-stop distance summed over the itinerary, miles',
    distance_group UInt8 COMMENT 'distance in 500-mile bands',
    miles_flown UInt32 COMMENT 'Miles actually flown, including connections',
    itin_geo_type UInt8 COMMENT '0 international, 1 non-contiguous domestic (Alaska, Hawaii, territories), 2 contiguous'
)
ENGINE = MergeTree
ORDER BY (year, quarter, origin, itin_id)
SETTINGS disk = 'datasets', refresh_parts_interval = 86400;

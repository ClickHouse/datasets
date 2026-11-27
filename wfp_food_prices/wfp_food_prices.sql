-- Monthly food prices from about 5,000 markets in 99 countries, collected by the World Food Programme.
--
-- WFP monitors markets wherever it works - mostly low-income and crisis-affected countries -
-- and has published what it found since the early 1990s: maize in Malawi, bread in Afghanistan,
-- millet in Niger, fuel and wages too. One row is the price of one commodity, in one unit, in one
-- market, in one month (`date` is always the 15th), in the local currency and converted to US
-- dollars.
--
--     SELECT date, price, currency, usd_price FROM datasets.wfp_food_prices
--     WHERE country_iso3 = 'AFG' AND commodity = 'Bread' AND market = 'Kabul' ORDER BY date
--
-- `price_flag` says where a number came from: `actual` is a price collected in that market,
-- `aggregate` is WFP's average over markets (a national or regional figure, usually filed under
-- a market called 'National Average' or the region's name). Do not average the two together.
-- `usd_price` uses WFP's exchange rate for the month and is empty for 2,455 rows.
--
-- World Food Programme, via the Humanitarian Data Exchange. CC BY 3.0 IGO: attribute to WFP.
ATTACH TABLE datasets.wfp_food_prices UUID '091dd7f7-e423-5fbb-88ba-0984759c05db'
(
    country_iso3 LowCardinality(String),
    commodity_id UInt32,
    market_id UInt32,
    date Date COMMENT 'The month, always written as its 15th',
    commodity LowCardinality(String),
    category LowCardinality(String) COMMENT 'cereals and tubers, pulses and nuts, non-food, ...',
    unit LowCardinality(String) COMMENT 'KG, L, 50 KG, Day (for wages), ...',
    price_type LowCardinality(String) COMMENT 'Retail, Wholesale, Producer or Farm Gate',
    price_flag LowCardinality(String) COMMENT 'actual, aggregate, or actual,aggregate',
    currency LowCardinality(String) COMMENT 'ISO 4217 code of the local currency',
    price Float64 COMMENT 'In the local currency, per unit',
    usd_price Nullable(Float64) COMMENT 'Converted at WFP''s exchange rate for the month',
    market String,
    admin1 LowCardinality(String),
    admin2 String,
    latitude Nullable(Float64),
    longitude Nullable(Float64)
)
ENGINE = MergeTree
ORDER BY (country_iso3, commodity_id, market_id, date)
SETTINGS disk = 'datasets', refresh_parts_interval = 86400;

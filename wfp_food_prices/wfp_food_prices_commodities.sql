-- The commodities WFP prices: 1,218 of them, each in one of eight categories.
--
-- A commodity is often a product and a quality or origin at once - 'Rice (imported)', 'Rice
-- (local)', 'Rice (high quality)' are separate ids - and the non-food category holds fuel, soap,
-- exchange rates and daily wages.
--
-- World Food Programme, via the Humanitarian Data Exchange. CC BY 3.0 IGO.
ATTACH TABLE datasets.wfp_food_prices_commodities UUID '08e3fdbc-8e37-5cd4-be0d-71bc133211ad'
(
    commodity_id UInt32,
    category LowCardinality(String),
    commodity String
)
ENGINE = MergeTree
ORDER BY commodity_id
SETTINGS disk = 'datasets', refresh_parts_interval = 86400;

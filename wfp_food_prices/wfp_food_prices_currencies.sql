-- The currencies prices are quoted in, by ISO 4217 code and name.
--
-- 128 codes. Prices are in the local currency of the market; a country that changed currency or
-- redenominated appears under more than one.
--
-- World Food Programme, via the Humanitarian Data Exchange. CC BY 3.0 IGO.
ATTACH TABLE datasets.wfp_food_prices_currencies UUID '3d495429-7624-5ed5-95c0-13cd0cdf56c8'
(
    code String,
    name String
)
ENGINE = MergeTree
ORDER BY code
SETTINGS disk = 'datasets', refresh_parts_interval = 86400;

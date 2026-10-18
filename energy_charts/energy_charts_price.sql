-- Day-ahead spot market prices for European bidding zones, in EUR/MWh.
--
--     -- Hours when German power was worth less than nothing.
--     SELECT toYear(time) AS y, countIf(price < 0) AS negative_hours, round(min(price)) AS floor
--     FROM datasets.energy_charts_price WHERE bidding_zone = 'DE-LU' GROUP BY y ORDER BY y
--
-- NOT EVERY ZONE IS HERE, AND THAT IS A LICENCE QUESTION. The API returns a `license` field with
-- every price response, and for most bidding zones it reads:
--
--     "The data provided herein is for private and internal use only. The utilization of any
--      data, whether in its raw or derived form, for external or commercial purposes is expressly
--      prohibited."
--
-- That is EPEX SPOT's terms coming through, and it rules those zones out of a public dataset. For
-- the zones Bundesnetzagentur republishes through SMARD the same field reads CC BY 4.0, and those
-- are the ones loaded here. The loader reads the field per zone on every run rather than carrying
-- a list, so a zone that changes licence either way is followed rather than guessed at; the
-- monitor asserts that nothing restricted is in the table.
ATTACH TABLE datasets.energy_charts_price UUID '93542dab-666a-595e-bbe6-8d54cc81910a'
(
    -- DE-LU, FR, NL, PL, … ENTSO-E bidding zone codes, which are not country codes: Norway has
    -- five, Italy a dozen, and Germany shares one with Luxembourg.
    bidding_zone LowCardinality(String),
    time DateTime,                              -- start of the interval, UTC
    price Float64                               -- EUR/MWh; negative is normal and is kept
)
ENGINE = MergeTree
-- No PARTITION BY. Every partition is a separate set of objects to create, merge and delete on a
-- disk that manages a few object operations a second, and parts never merge across a partition
-- boundary - so the column that would have been the partition key goes at the front of the sort
-- key instead, where it prunes just as well and costs nothing.
PARTITION BY tuple()
ORDER BY (bidding_zone, time)
SETTINGS disk = 'energy_charts', refresh_parts_interval = 3600;

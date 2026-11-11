-- The national accounts of the United States: GDP and everything it is made of.
--
-- The Bureau of Economic Analysis's NIPA tables - gross domestic product, personal income and
-- outlays, government receipts and expenditures, foreign transactions, saving and investment -
-- as 3.55 million observations of 10,750 series, annual from 1929, quarterly from 1947, monthly
-- from 1959. This is where the GDP number comes from.
--
--     -- Real GDP, quarterly, at an annual rate, in billions of chained 2017 dollars.
--     SELECT date, value FROM datasets.bea_observations
--     WHERE series = 'A191RX' AND freq = 'Q' ORDER BY date
--
-- The same series is published at several frequencies and they are different rows of this table,
-- not different tables: `freq` is part of the key. A query that forgets it gets the annual and
-- the quarterly figures of the same year interleaved, which for a level series at an annual rate
-- looks like noise and for a percent-change series looks like a different economy.
--
-- `date` is the **first** day of the period, as in [`bls`](../bls/) and unlike
-- [`frb`](../frb/), which dates a period at its end. Three federal agencies, two conventions.
--
-- There are no missing values. Every one of the 3,550,901 rows parses as a number once the
-- thousands separators come off - BEA writes "105,322" rather than 105322 - which is unusual
-- enough among the statistical agencies to be worth saying.
ATTACH TABLE datasets.bea_observations UUID 'd000a91a-b47f-5d45-8d66-061ffb397e1c'
(
    -- BEA's series code: 'A191RC' is nominal GDP, 'A191RX' real GDP, 'A191RL' its percent
    -- change. The last letter is the metric - C current dollars, X chained dollars, L percent
    -- change - and bea_series spells it out.
    series String,
    freq LowCardinality(String),                -- 'A' annual, 'Q' quarterly, 'M' monthly
    -- The period exactly as BEA writes it: '1929', '1947Q1', '1967M01'. Kept beside `date`
    -- because it is what the source's own documentation and its API speak.
    period String,
    date Date32,                                -- the first day of that period; Date32 for 1929
    -- One number. The unit is a property of the series - billions of dollars, an index, a
    -- percentage - and bea_series.metric and bea_series.default_scale say which.
    value Float64
)
ENGINE = MergeTree
ORDER BY (series, freq, date)
SETTINGS disk = 'datasets', refresh_parts_interval = 21600;

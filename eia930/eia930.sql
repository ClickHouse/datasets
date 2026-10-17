-- Hourly electricity demand, generation by fuel, interchange and CO2 for every US balancing
-- authority: 78 million hours of how the American grid actually ran.
--
-- Form EIA-930 is the one open dataset that covers the whole United States at the hour. Every
-- balancing authority - the entities that keep supply and demand matched in real time, from CISO
-- and PJM down to single-utility islands - reports its demand, its generation split by fuel, and
-- every megawatt it traded with each neighbour. It is the data behind every "renewables hit X% of
-- the grid today" headline, and it is a 665 MB download with no API key.
--
--     -- Solar's share of California's generation, by month.
--     SELECT toStartOfMonth(time) AS m,
--            sumIf(value, fuel = 'SUN') / sumIf(value, measure = 'NG' AND fuel = '') AS solar_share
--     FROM datasets.eia930 WHERE ba = 'CISO' AND measure = 'NG' GROUP BY m ORDER BY m
--
-- THE SERIES ID IS THE SCHEMA. EIA encodes everything in a dotted string and this table takes it
-- apart, because `EBA.PJM-BC.D.H` is not something anyone should have to parse in a WHERE clause:
--
--   EBA.<ba>-ALL.D.H            demand                       ba=PJM  measure=D
--   EBA.<ba>-<zone>.D.H         demand for a PJM zone        subregion=BC
--   EBA.<ba>-ALL.DF.H           day-ahead demand forecast
--   EBA.<ba>-ALL.NG.H           net generation, all fuels    fuel=''
--   EBA.<ba>-ALL.NG.<fuel>.H    net generation by fuel       fuel=SUN
--   EBA.<ba>-ALL.TI.H           total net interchange
--   EBA.<ba>-<other>.ID.H       interchange with one neighbour   counterparty=<other>
--   EBA.<ba>.CO2.EM.<fuel>.H    CO2 emissions                measure=CO2 fuel=COL
--
-- The second field means three different things depending on the measure - a subregion for demand
-- and generation, a counterparty for interchange, nothing at all for CO2 - which is exactly the
-- sort of thing that is obvious once written down and invisible in a dotted string.
--
-- UTC ONLY, deliberately. EIA publishes every series twice, once suffixed H in UTC and once HL on
-- the balancing authority's local clock: `20261016T06` and `20261015T23-07` are the same hour of
-- the same measurement. Loading both would double the table with no new information and, worse,
-- make every count() and every sum() silently wrong by a factor of two for anyone who did not
-- think to filter. The local-time series is skipped. To get local time back you need each BA's
-- timezone, which EIA publishes separately from this file.
--
-- `value` is Nullable and 1.2% of it is NULL. That is EIA saying "this balancing authority did not
-- report this hour", which is not the same as zero and must not be stored as zero - a missing hour
-- and an hour of no solar generation at midnight look identical once you do.
--
-- The data is as published, which includes the impossible. Nine values across four series exceed
-- a hundred million: PJM's Dominion zone reports a demand of 1,526,640,000 MWh for the hour of
-- 2021-10-19T03, which is about four thousand times the entire United States. The monitor
-- tolerates a handful of these rather than pretending they are not there.
ATTACH TABLE datasets.eia930 UUID 'a5fc65f9-c1f7-53e7-a77d-2c65072b64ea'
(
    time DateTime,                              -- start of the hour, UTC
    ba LowCardinality(String),                  -- balancing authority code: CISO, PJM, MISO, ERCO…
    measure LowCardinality(String),             -- D, DF, NG, TI, ID, CO2
    -- The fuel for a generation or emissions series, '' for a total. COL coal, NG natural gas,
    -- NUC nuclear, OIL petroleum, SUN solar, WND wind, WAT hydro, OTH other, UNK unknown. The CO2
    -- series use this field for their own vocabulary instead: EM emitted, CON consumed, IMPR
    -- imported, EXPR exported.
    fuel LowCardinality(String),
    subregion LowCardinality(String),           -- a PJM/MISO zone, '' when the series is ALL
    counterparty LowCardinality(String),        -- the other BA, for measure = 'ID'
    value Nullable(Float64)                     -- MWh, or metric tons CO2; NULL = not reported
)
ENGINE = MergeTree
-- A year per partition: eight of them, which is enough to make a year-range query skip the rest
-- and few enough to cost nothing on object storage. The load unit is the whole file, so the
-- partition is not the unit of recovery here - drop_parts_of is.
PARTITION BY toYear(time)
-- Demand for one balancing authority over time, and generation by fuel for one, are the two
-- queries this dataset exists for. Both are a seek on this key.
ORDER BY (ba, measure, fuel, time)
SETTINGS disk = 'datasets', refresh_parts_interval = 3600;

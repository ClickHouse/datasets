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
    -- WHAT ba ACTUALLY IS, because EIA mixes three levels of aggregation into one field and says
    -- so nowhere in the series id. 'ba' is a real balancing authority; 'region' is one of EIA's
    -- thirteen groupings of them (MIDA, TEX, CAL, …); 'country' is US48, the entire Lower 48.
    --
    -- They overlap completely. MIDA *is* PJM - both reported 846-848 TWh of net generation in
    -- 2024 - and US48 is all of it again, 4,170 TWh. A GROUP BY over this table without a filter
    -- on scope triple-counts, which is how a perfectly reasonable "generation mix by year" query
    -- returns more natural gas than the United States produces.
    scope LowCardinality(String),
    measure LowCardinality(String),             -- D, DF, NG, TI, ID, CO2
    -- The fuel for a generation or emissions series, '' for a total. COL coal, NG natural gas,
    -- NUC nuclear, OIL petroleum, SUN solar, WND wind, WAT hydro, OTH other, UNK unknown.
    --
    -- The CO2 series put a vocabulary of their own in this field. COL, NG, OIL and OTH mean
    -- emissions GENERATED from that fuel; CON, IMPR and EXPR mean emissions consumed, imported
    -- and exported, where consumed = generated + imported - exported. Adding all of them up
    -- counts the same tonne three times. CER and GER are something else again: four series that
    -- hold an emissions *intensity* in tonnes per megawatthour, which EIA nonetheless labels
    -- "CO2 metric tons" in the units field - a sum over the CO2 measure that does not exclude
    -- them is adding numbers between 0 and 1.6 to numbers in the millions.
    --
    -- Emissions generated is CON + EXPR - IMPR. The per-fuel series look like the obvious route
    -- and are not: they are sparse, 361 hours of PJM's 2025 against 8,760 of CON.
    fuel LowCardinality(String),
    subregion LowCardinality(String),           -- a PJM/MISO zone, '' when the series is ALL
    counterparty LowCardinality(String),        -- the other BA, for measure = 'ID'
    value Nullable(Float64)                     -- MWh, or metric tons CO2; NULL = not reported
)
ENGINE = MergeTree
-- No PARTITION BY. Every partition is a separate set of objects to create, merge and delete on a
-- disk that manages a few object operations a second, and parts never merge across a partition
-- boundary - so the column that would have been the partition key goes at the front of the sort
-- key instead, where it prunes just as well and costs nothing.
PARTITION BY tuple()
-- scope first, so that the overwhelmingly common "real balancing authorities only" filter is a
-- prefix rather than a scan, and because getting it wrong is the one mistake this table invites.
-- Then demand for one balancing authority over time, and generation by fuel for one, which are
-- the two queries this dataset exists for.
ORDER BY (scope, ba, measure, fuel, time)
SETTINGS disk = 'datasets', refresh_parts_interval = 3600;

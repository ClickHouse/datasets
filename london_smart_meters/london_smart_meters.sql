-- Low Carbon London: half-hourly electricity consumption for 5,567 London households,
-- November 2011 to February 2014.
--
-- Everything else in this collection measures electricity at the level of a grid: a balancing
-- authority in eia930, a country in energy_charts. This measures it at the level of a kettle.
-- 167 million half-hours of what individual homes actually did, which is the resolution at which
-- demand-response, electric vehicles, heat pumps and time-of-use tariffs are either real or not.
--
--     -- The evening peak, household by household rather than system-wide.
--     SELECT toHour(time) * 2 + intDiv(toMinute(time), 30) AS half_hour,
--            round(avg(kwh), 4) AS mean_kwh
--     FROM datasets.london_smart_meters
--     WHERE kwh IS NOT NULL GROUP BY half_hour ORDER BY half_hour
--
-- IT IS AN EXPERIMENT, NOT A SURVEY. UK Power Networks put about 1,100 of these households on a
-- dynamic time-of-use tariff for the whole of 2013 and left the rest on a flat rate. `tariff` is
-- which arm a household was in - 'Std' or 'ToU' - and london_smart_meters_tariff says which price
-- band was in force in each half hour of 2013. The ToU households are therefore NOT a random
-- sample of London, and the difference between the two arms is the point of the dataset rather
-- than a confound to be controlled away.
--
-- A GAP IS NOT A ZERO. The source writes the string `Null` where a meter did not report - about
-- one reading in thirty thousand - and that is kept as NULL rather than as 0. A half hour of no
-- consumption and a half hour of no reading are different facts about a house.
ATTACH TABLE datasets.london_smart_meters UUID 'f40bc1eb-8e93-5edb-9916-5f5e910b9234'
(
    -- MAC000002 … MAC005567. Pseudonymous: the project published no addresses, no names and no
    -- postcodes, and this loader adds nothing to them.
    household LowCardinality(String),
    tariff LowCardinality(String),              -- 'Std' flat rate, or 'ToU' dynamic time-of-use
    time DateTime,                              -- end of the half hour, London local time
    kwh Nullable(Float32)                       -- consumption over the half hour; NULL = no reading
)
ENGINE = MergeTree
-- No PARTITION BY. Every partition is a separate set of objects to create, merge and delete on a
-- disk that manages a few object operations a second, and parts never merge across a partition
-- boundary - so the column that would have been the partition key goes at the front of the sort
-- key instead, where it prunes just as well and costs nothing.
PARTITION BY tuple()
-- A household's own history is the query this dataset exists for: its daily shape, its response
-- to a price signal, its load factor. Everything else is an aggregate over all of them, which
-- reads the table whatever the sort key says.
ORDER BY (household, time)
SETTINGS disk = 'london_smart_meters', refresh_parts_interval = 86400;

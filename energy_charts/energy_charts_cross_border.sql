-- Electricity crossing European borders, in gigawatts, both as traded and as it physically flowed.
--
--     -- France's biggest export relationships over a year.
--     SELECT neighbour, round(sum(value) / 4, 1) AS net_gwh   -- quarter-hours to hours
--     FROM datasets.energy_charts_cross_border
--     WHERE kind = 'physical' AND country = 'fr' AND neighbour != '' AND toYear(time) = 2025
--     GROUP BY neighbour ORDER BY net_gwh
--
-- TWO KINDS, AND THEY DISAGREE ON PURPOSE. `scheduled` is what was commercially traded between two
-- countries; `physical` is what the wires actually carried. They are not the same number and the
-- difference is the whole subject of loop flows - power sold from Germany to Austria taking a
-- detour through Poland and the Czech Republic because electricity follows impedance, not
-- contracts. Keeping both in one table with a `kind` column is what makes that difference one
-- query instead of two datasets.
--
-- SIGN. Positive is import into `country`, negative is export from it. Every border therefore
-- appears twice, once from each side, with opposite signs - and the monitor checks that they
-- really do cancel, which is the strongest consistency check this dataset has.
ATTACH TABLE datasets.energy_charts_cross_border UUID 'd3a37ba5-7898-5e59-aff6-9b9b5940b74b'
(
    kind LowCardinality(String),                -- 'scheduled' (cbet) or 'physical' (cbpf)
    country LowCardinality(String),             -- lower-case ISO-3166 alpha-2
    -- The country on the other side, same coding. '' is the source's own 'sum' series: the net
    -- over all of this country's borders at once. It is a total of the rows beside it, so filter
    -- it out before summing - the same aggregate-in-the-key-column trap as `scope` next door.
    neighbour LowCardinality(String),
    time DateTime,                              -- start of the interval, UTC
    value Float64                               -- GW; + import, - export
)
ENGINE = MergeTree
-- No PARTITION BY. Every partition is a separate set of objects to create, merge and delete on a
-- disk that manages a few object operations a second, and parts never merge across a partition
-- boundary - so the column that would have been the partition key goes at the front of the sort
-- key instead, where it prunes just as well and costs nothing.
PARTITION BY tuple()
ORDER BY (kind, country, neighbour, time)
SETTINGS disk = 'energy_charts', refresh_parts_interval = 3600;

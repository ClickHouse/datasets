-- Spot instance prices across AWS, Azure and GCP, from 2014 to now.
--
-- What a discarded server-hour cost, minute by minute, for every instance type in every zone the
-- three big clouds sell one in. The live half of this table is collected from the AWS API every
-- five minutes; the historical half is an archive import reaching back to February 2014.
--
--     -- What an m5.large cost in Ireland, by month.
--     SELECT toStartOfMonth(date) AS m, round(avg(price), 4), round(min(price), 4)
--     FROM datasets.spot_prices
--     WHERE cloud = 'aws' AND region = 'eu-west-1' AND instance_type = 'm5.large'
--       AND product = 'Linux/UNIX' GROUP BY m ORDER BY m
--
-- There are two kinds of row in here and mixing them silently is the mistake to avoid.
-- `observation` says which:
--
--   'event'     AWS told us the price CHANGED to this, at this instant. Irregular by nature -
--               a quiet instance type emits nothing for hours, a busy one emits every minute.
--   'snapshot'  somebody asked what the price WAS, on a fixed cadence - every ten minutes for
--               AWS, hourly for Azure and GCP.
--
-- Counting rows therefore measures different things for the two: for events it is how often the
-- price moved, for snapshots how long the collector ran. avg(price) over events is an average of
-- changes, not an average over time, and the two differ whenever a price sits still. For a
-- time-weighted answer use the snapshots, or weight events by how long each lasted.
--
-- Azure has eight days with no region, and they are in here with `region` empty rather than
-- dropped. Between 2023-06-16 08:00 and 2023-06-24 15:00 SpotLake's Azure collector emitted a
-- CSV with no Region column at all - 200 hourly files, 4,663,200 otherwise-good observations.
-- The place is not recoverable from the file or from its path, so the choice was to lose them
-- or to carry them unlabelled, and they are carried. `region = ''` selects exactly that window
-- and nothing else anywhere in the table; any query that groups by region will show it as its
-- own bucket, which is the intended warning.
--
-- `zone` IS NOT THE SAME KIND OF NAME IN BOTH HALVES, and this is an AWS trap rather than one of
-- ours. The API half carries AVAILABILITY ZONE NAMES ('us-east-1a'); the SpotLake half carries
-- Availability zone IDS ('use1-az1'). They are not interchangeable: a zone NAME is a per-account
-- alias, so one account's us-east-1a is a different building from another's, while the ID is
-- stable for everybody. Joining the two halves on `zone` silently compares different places.
-- Region, instance type and time join fine.
--
-- Prices are USD per hour as the provider published them, with no currency conversion and no
-- correction for the on-demand price moving underneath. `savings_pct` is the provider's own
-- arithmetic where it gave one, not ours.
--
-- What is and is not covered. AWS events run from 2014-02-16 to now with TWO GAPS: 2015-08-24 to
-- 2016-12-04, fifteen months for which no archive was available, and 2026-01-07 to 2026-08-16,
-- between where the Cloud mirror stops and the furthest back the API would still answer.
-- December 2020 is NOT missing, despite what the shape of the yearly tars suggests.
-- 2024-06-08 to 2026-01-07 comes from a second collector running the same API loop - the one
-- the 2024 JSON archive came from, and identical to it where both exist. It is copied only into
-- windows where our own collector was silent, because its zone names are another account's
-- aliases; its ledger units in spot_prices_sources are 'aws-api/cloud/<from>'.
-- Azure and GCP exist only for 2023-01 to 2024-05, the window SpotLake published. Azure regions
-- are SpotLake's display names ('EU North'), not Azure region ids ('northeurope').
--
-- Counting events across November 2017 measures AWS's pricing model, not the market. Until then
-- spot was a real auction and the clearing price moved constantly: 36.9 million price changes in
-- November 2017. AWS then replaced bidding with prices that "adjust gradually", and December
-- 2017 has 3.0 million and January 2018 has 738 thousand - a fiftyfold collapse in six weeks
-- that is a change of mechanism, not of demand. It is why 2017 alone holds 410 million of this
-- table's AWS events and the five years after it hold fewer between them.
--
-- Sources and their terms are in spot_prices/LICENSE-spot-prices.txt; per-source coverage and
-- row counts are in [spot_prices_sources](../spot_prices/).
ATTACH TABLE datasets.spot_prices UUID '7bcaafae-9c64-568e-adb7-67bf85829360'
(
    cloud LowCardinality(String) COMMENT 'aws, azure or gcp',
    region LowCardinality(String),
    -- Availability zone. A NAME for aws-api rows, an ID for spotlake rows, empty for GCP and
    -- Azure, which price per region. See above - these do not join to each other.
    zone LowCardinality(String),
    instance_type LowCardinality(String),
    -- Azure's tier, 'Basic' or 'Standard'. Empty elsewhere.
    instance_tier LowCardinality(String),
    -- The operating system and licence the price is for: 'Linux/UNIX', 'Windows', 'SUSE Linux',
    -- 'Red Hat Enterprise Linux', and the '(Amazon VPC)' variants the older API returned
    -- separately. AWS prices these differently; a query that does not pin it averages four
    -- different products together. Empty outside the AWS event feed.
    product LowCardinality(String),
    price Decimal64(6) COMMENT 'Spot price, USD per hour, as published',
    -- The on-demand price for the same thing at the same moment, where the source gave one.
    -- 0 means not supplied, which is every event row.
    on_demand_price Decimal64(6),
    savings_pct Float32 COMMENT 'The source''s own spot-versus-on-demand saving; 0 where not supplied',
    -- SpotLake's interruption-frequency bucket, 1 to 3 in half steps. -1 IS THE SOURCE'S OWN
    -- 'unknown', kept rather than translated, and it is also what every event row carries.
    interruption_frequency Float32,
    -- SpotLake's placement score, 1 to 3. 0 means not supplied.
    placement_score UInt8,
    time DateTime,
    date Date DEFAULT toDate(time),
    observation LowCardinality(String) COMMENT '''event'' or ''snapshot'' - see above',
    source LowCardinality(String) COMMENT '''aws-api'' or ''spotlake'''
)
ENGINE = ReplacingMergeTree
-- Replacing with the whole row in the key, which deduplicates exact repeats and nothing else.
-- That is what the real-time collector needs: it re-asks for an overlapping window every five
-- minutes and would otherwise insert the same price change again on every pass.
--
-- No PARTITION BY. The date sits mid-key where a partition would have gone, so a region and
-- instance type on a day is one contiguous run; cloud leads because no question spans two.
ORDER BY (cloud, region, instance_type, product, date, zone, time, price)
SETTINGS disk = 'datasets', refresh_parts_interval = 60;

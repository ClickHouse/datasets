-- Not what spot capacity costs, but whether you can actually have it.
--
-- A placement score answers a different question from a price: "if I ask for N of this instance
-- type in this zone right now, am I likely to get them?" AWS and Azure both publish one, both on
-- a 1-to-3 scale, and this table is that signal asked repeatedly at up to eleven different sizes
-- - so it shows capacity tightening and loosening in a way a price curve does not. Companion to
-- [spot_prices](../spot_prices/), which has the prices.
--
-- IT IS SAMPLE MONTHS, NOT A CONTINUOUS SERIES, and that is the first thing to know before
-- plotting anything from it. The source is a paper's reproducibility artifact rather than an
-- archive service, so it contains the months the paper needed: JUNE 2025 and MARCH 2026 for the
-- scores, plus six days of JANUARY 2024 for the AWS target-capacity probe. There is nothing in
-- between and nothing either side. Treat each month as its own experiment.
--
--     -- Where was it hardest to get fifty machines at once, in March 2026?
--     SELECT region, round(avg(score), 2) AS s FROM datasets.spot_placement_scores
--     WHERE cloud = 'aws' AND target_capacity = 50 AND date >= '2026-03-01' AND score >= 0
--     GROUP BY region ORDER BY s LIMIT 10
--
-- `target_capacity` IS THE WHOLE POINT OF THIS TABLE and ignoring it averages nonsense. The same
-- instance type in the same zone scores 3 for one machine and 1 for fifty; every query that does
-- not pin or group by it is mixing those together. The archive asked for 1, 5, 10, ... 50.
--
-- AND THE CAPACITIES ARE NOT SIMULTANEOUS, which is the trap that follows from it. The main
-- stream asks for ONE capacity per ten-minute slot and rotates through the eleven, so a given
-- instant carries exactly one `target_capacity` and two capacities are always an hour and fifty
-- minutes apart. Comparing them is comparing different moments; over a month that averages out,
-- over an afternoon it does not. The `spotlake-azure-specific` rows are the exception and that
-- is why they exist - June 2025, every capacity inside the same cycle - as are the
-- `spotlake-targetcapacity` rows, the January 2024 AWS probe, which asked for 2, 3, 4, 5, 20 and
-- 30 together. Those two are where a same-instant comparison is actually sound.
--
-- SCORE -1 IS NOT A LOW SCORE. It is the vendor declining to answer - Azure's
-- `RestrictedSkuNotAvailable` and `DataNotFoundOrStale`, which mean the subscription may not
-- buy that SKU there at all, rather than that capacity is tight. It is 42% of the Azure rows.
-- Exclude it from averages; counting it is a measure of catalogue coverage, not of capacity.
--
-- THE SCALE IS ORDINAL, NOT A PROBABILITY. 3 is "very likely", 1 is "unlikely", and the vendors
-- publish no mapping to a success rate. Azure's own stream spells them 'High'/'Medium'/'Low',
-- which this table stores as 3/2/1; the paper's provisioning experiments are what tie them to
-- real outcomes, and they are not in here.
--
-- `zone` IS PART OF WHAT IDENTIFIES A ROW, for both clouds. AWS's is an availability zone ID
-- ('usw2-az2'), the same vocabulary the SpotLake half of spot_prices uses, so those two join.
-- Azure's is '1', '2' or '3' - zone NUMBERS, which are per-subscription aliases rather than
-- stable ids - or 'Single' in regions that have no zones. A region, an instance type and a
-- capacity is NOT unique without it: one Azure file carries 146,169 rows over 61,078 such
-- triples, because most SKUs are scored in all three zones separately.
--
-- Source and terms: SpotLake / Kookmin University, CC BY 4.0 - see
-- spot_prices/LICENSE-spot-prices.txt. This half comes from the FGCS reproducibility artifact
-- (doi 10.5281/zenodo.20351146) rather than the monthly archive, and the January 2024 AWS probe
-- in it is, in the authors' words, the sole surviving copy.
--
-- THE SOURCE CARRIES TWO COLUMNS THIS TABLE DELIBERATELY DROPS. Its `T3` and `T2` are the
-- largest capacity still scoring 3 and still scoring 2 - but within one file they are just
-- `target_capacity` repeated wherever the score matches, verified exactly, so they are
-- recomputable here with max(target_capacity) and carry nothing a row does not already say.
ATTACH TABLE datasets.spot_placement_scores UUID 'abe7ee77-f219-5933-8848-6184a56b89e5'
(
    cloud LowCardinality(String) COMMENT 'aws or azure; GCP publishes no placement score',
    -- AWS region ids ('us-west-2'); Azure's SpotLake DISPLAY names ('UK West'), which match the
    -- azure rows of spot_prices and do not match Azure's own region ids.
    region LowCardinality(String),
    -- AWS gives an availability zone ID ('usw2-az2'), the same vocabulary the SpotLake half of
    -- spot_prices uses. Azure gives '1', '2' or '3' - its per-subscription zone numbers, which
    -- are aliases rather than stable ids - or 'Single' where the region has no zones. Kept
    -- verbatim; the two clouds' values are not comparable and do not join to each other.
    zone LowCardinality(String) COMMENT 'AWS AZ id; Azure 1/2/3 or Single',
    instance_type LowCardinality(String),
    instance_tier LowCardinality(String) COMMENT 'Azure''s ''Basic'' or ''Standard''; empty for AWS',
    target_capacity UInt16 COMMENT 'How many instances were asked for - see above',
    score Int8 COMMENT '3 likely, 2 moderate, 1 unlikely, -1 the vendor would not say',
    time DateTime,
    date Date DEFAULT toDate(time),
    source LowCardinality(String) COMMENT 'Which stream of the archive this row came from'
)
ENGINE = ReplacingMergeTree
-- No PARTITION BY, as everywhere in this collection. The date sits where a partition key would
-- have gone; cloud leads because the two halves share no instance type or region vocabulary.
-- instance_tier sits beside instance_type because together they are the SKU: Azure sells
-- 'A1' as both Basic and Standard, and without the tier those two collapse onto one key.
ORDER BY (cloud, region, instance_type, instance_tier, date, zone, target_capacity, time)
SETTINGS disk = 'datasets', refresh_parts_interval = 86400;

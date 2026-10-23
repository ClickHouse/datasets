-- The daily probability that each CVE will be exploited, every day since 2021.
--
-- EPSS is a model, retrained periodically, that scores every published CVE from 0 to 1 for the
-- chance of exploitation activity in the next thirty days. This table is its whole history: one
-- row per CVE per day, which is a few hundred million of them.
--
--     -- What the model thought of Log4Shell, day by day, as the world found out.
--     SELECT score_date, epss, percentile FROM datasets.cve_epss
--     WHERE cve_id = 'CVE-2021-44228' ORDER BY score_date
--
-- THE SCORE IS A FORECAST AND THE HISTORY IS THE POINT. A single day's scores are available from
-- FIRST directly; what a table of every day gives you is the shape - how fast the model reacted
-- to a disclosure, which CVEs it was early on, and how its opinion of an old CVE decays. Taking
-- one day and treating it as a fact about the CVE throws that away.
--
-- SCORES ARE NOT COMPARABLE ACROSS MODEL VERSIONS. EPSS has been retrained several times (v1,
-- v2, v3, and the dated v2026.x series) and each retraining moves every score at once - a jump
-- on a particular date is usually the model changing its mind about the world, not the world
-- changing. `model_version` is recorded per row so a series can be read with that in view.
--
-- NINE DAYS ARE MISSING AND ALWAYS WILL BE: 2021-04-22 through 26, 2021-06-07, 2021-06-18,
-- 2022-07-14 and 2024-12-01. FIRST never published a file for them - 2024-12-01 answers with a
-- 111-byte stub - so a gap in the series on those dates is the source's, not the loader's.
--
-- `percentile` IS 0 FOR THE EARLIEST DAYS, because EPSS v1 files carry only `cve,epss` - the
-- column did not exist until 2022. Zero is also a legal percentile, so the way to tell a v1 day
-- apart is that every row of it has percentile 0 and model_version is empty.
--
-- `percentile` IS RANK WITHIN THAT DAY, which is what makes cross-day comparison safe when the
-- raw score is not: a CVE at the 99th percentile was in the worst 1% on that day under that
-- model, whatever the absolute numbers were doing.
--
-- EPSS is published by FIRST.org under CC BY 4.0.
ATTACH TABLE datasets.cve_epss UUID '79959618-28ad-511b-8ead-34a0367931ff'
(
    cve_id String,
    score_date Date,
    epss Float32 COMMENT 'Probability of exploitation activity in the next 30 days, 0 to 1',
    percentile Float32 COMMENT 'Rank among all CVEs scored that day',
    model_version LowCardinality(String)
)
ENGINE = MergeTree
-- The CVE leads the sort key because the question this table answers is almost always about one
-- CVE over time; the date second makes that read a contiguous run.
ORDER BY (cve_id, score_date)
SETTINGS disk = 'datasets', refresh_parts_interval = 300;

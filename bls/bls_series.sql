-- One row per series: what it measures, over what period, and what its identifier decodes to.
--
-- About ten million rows, which is the first surprise of this dataset - there are far more series
-- than anyone has ever looked at. Most of them are the deep cells of the injury, wage and
-- occupational surveys: one series per (industry x occupation x case characteristic x state), and
-- the great majority have a handful of observations or none.
--
--     -- Find a series by what it is called, which is how everybody actually starts.
--     SELECT series_id, label, begin_year, end_year FROM datasets.bls_series
--     WHERE survey = 'cu' AND label ILIKE '%gasoline%all types%U.S. city average%'
--
-- Search `label`, not `title`. Half the surveys publish no title at all and `label` is the column
-- that fills the gap; the difference between them is explained below.
--
-- `attrs` is where the identifier is taken apart. Every survey codes its series id out of its own
-- dimensions - the CPI uses area, item, seasonal, periodicity and base; JOLTS uses industry,
-- state, area, size class, data element and rate/level; the household survey uses thirty-eight -
-- and there is no common set, so they are a map rather than columns. The keys are the source's
-- own column names with `_code` kept, and each (key, value) pair resolves in bls_codes:
--
--     SELECT s.title, c.name AS area
--     FROM datasets.bls_series AS s
--     INNER JOIN datasets.bls_codes AS c
--         ON c.survey = s.survey AND c.dimension = 'area' AND c.code = s.attrs['area_code']
--     WHERE s.series_id = 'CUUR0300SA0'
--
-- `begin_year`/`end_year` are the source's own claim about the span, and they are not always what
-- bls_observations holds - a series the survey considers current can still have its last few
-- periods missing, and a discontinued survey keeps describing series whose data files were
-- withdrawn. Trust the observations for coverage and this for intent.
ATTACH TABLE datasets.bls_series UUID 'dd8921ab-d6ff-5f71-a774-06398ce30fc8'
(
    survey LowCardinality(String),              -- joins bls_surveys and bls_observations
    series_id String,                           -- joins bls_observations
    -- The sentence the BLS uses for it, and the only human-readable thing here: 'All items in
    -- U.S. city average, all urban consumers, seasonally adjusted'. It usually carries the unit
    -- and the seasonal adjustment. Six surveys do not publish one and it is empty for them.
    title String,
    -- The same thing, filled in where BLS leaves it blank. Thirty-four of the sixty-six surveys
    -- publish no `series_title` column at all - JOLTS, the state employment series, every one of
    -- the injury surveys - so for ten million series the only description that exists is the set
    -- of codes in `attrs`. This column is `title` where there is one and, where there is not, the
    -- names of those codes looked up in bls_codes and joined with commas, in alphabetical order of
    -- dimension: 'Total US, Hires, Total nonfarm, Level, Seasonally adjusted, ...'. It is
    -- constructed by the loader and is not published by BLS; `title` is what BLS said.
    label String,
    begin_year UInt16,
    begin_period LowCardinality(String),
    end_year UInt16,
    end_period LowCardinality(String),
    footnotes LowCardinality(String),           -- as in bls_observations: joins bls_codes
    -- Everything else the survey's series file carries, by its own column name: 'area_code',
    -- 'item_code', 'industry_code', 'seasonal', 'periodicity_code', 'base_period'. Between four
    -- and thirty-eight keys depending on the survey. Look at one before you filter on it:
    --     SELECT any(attrs) FROM datasets.bls_series WHERE survey = 'jt'
    attrs Map(LowCardinality(String), String),

    -- Full-text search over `title`, case-insensitively. The `preprocessor` folds each
    -- token as it is stored and folds the search term the same way at query time, so the column
    -- itself is untouched and `hasToken(title, 'Word')` matches whatever case the text used.
    --
    -- Only `hasToken`, `hasAllTokens` and `hasAnyTokens` read this index. `LIKE`, `ILIKE`,
    -- `position()`, `match()` and `multiSearchAny()` all scan the column whole - measured, not
    -- assumed. For a phrase, narrow with `hasAllTokens` and recheck adjacency with `position`.
    -- See "Full-text search" in the top-level README.
    INDEX title_text(title) TYPE text(tokenizer = 'splitByNonAlpha', preprocessor = lowerUTF8(title)) GRANULARITY 1
)
ENGINE = MergeTree
ORDER BY (survey, series_id)
SETTINGS disk = 'datasets', refresh_parts_interval = 21600;

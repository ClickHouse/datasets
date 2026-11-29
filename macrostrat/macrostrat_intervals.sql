-- Macrostrat time intervals: every chronostratigraphic interval in every timescale Macrostrat uses
-- - eons to ages, regional stages, magnetic polarity chrons - with top and bottom ages in Ma and the
-- ICS colour. From /api/v2/defs/intervals?all.
--
-- The typed columns are DEFAULT expressions over doc, so they are filled from it at insert time
-- and the record itself stays whole. Macrostrat's JSON gives some numbers as strings ("34.85300")
-- and others as numbers; the expressions read both. Licence CC BY 4.0: cite Peters, S.E. et al.,
-- Macrostrat: a platform for geological data integration and deep-time research (macrostrat.org).
ATTACH TABLE datasets.macrostrat_intervals UUID '3f88b414-683d-582d-8a9e-558281004511'
(
    int_id UInt32 DEFAULT ifNull(toUInt32OrNull(trim(BOTH '"' FROM JSONExtractRaw(doc, 'int_id'))), 0),
    name String DEFAULT JSONExtractString(doc, 'name'),
    abbrev String DEFAULT JSONExtractString(doc, 'abbrev'),
    t_age Nullable(Float64) DEFAULT toFloat64OrNull(trim(BOTH '"' FROM JSONExtractRaw(doc, 't_age'))) COMMENT 'Ma',
    b_age Nullable(Float64) DEFAULT toFloat64OrNull(trim(BOTH '"' FROM JSONExtractRaw(doc, 'b_age'))) COMMENT 'Ma',
    int_type LowCardinality(String) DEFAULT JSONExtractString(doc, 'int_type') COMMENT 'eon, era, period, epoch, age, chron, ...',
    color LowCardinality(String) DEFAULT JSONExtractString(doc, 'color'),
    timescales Array(String) DEFAULT arrayMap(x -> JSONExtractString(x, 'name'), JSONExtractArrayRaw(doc, 'timescales')) COMMENT 'Names of the timescales the interval belongs to',
    doc String CODEC(ZSTD(3)) COMMENT 'The record exactly as the API returned it, JSON. Every typed column above is derived from it; fields not broken out - nested lithology proportions, references, attributes - are here: JSONExtract(doc, ''lith'', ''Array(JSON)'')'
)
ENGINE = MergeTree
ORDER BY (int_id)
SETTINGS disk = 'datasets', refresh_parts_interval = 21600;

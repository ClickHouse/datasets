-- Macrostrat drilling sites: the offshore boreholes of DSDP, ODP and IODP that the eODP project
-- turned into columns - leg, site, hole, location, penetration, recovery, dates. From
-- /api/v2/defs/drilling_sites?all.
--
-- The typed columns are DEFAULT expressions over doc, so they are filled from it at insert time
-- and the record itself stays whole. Macrostrat's JSON gives some numbers as strings ("34.85300")
-- and others as numbers; the expressions read both. Licence CC BY 4.0: cite Peters, S.E. et al.,
-- Macrostrat: a platform for geological data integration and deep-time research (macrostrat.org).
ATTACH TABLE datasets.macrostrat_drilling_sites UUID 'a9dc02ce-7950-5778-a683-b26c459c6277'
(
    epoch LowCardinality(String) DEFAULT JSONExtractString(doc, 'epoch') COMMENT 'DSDP, ODP or IODP',
    leg String DEFAULT JSONExtractString(doc, 'leg'),
    site String DEFAULT JSONExtractString(doc, 'site'),
    hole String DEFAULT JSONExtractString(doc, 'hole'),
    lat Nullable(Float64) DEFAULT toFloat64OrNull(trim(BOTH '"' FROM JSONExtractRaw(doc, 'lat'))),
    lng Nullable(Float64) DEFAULT toFloat64OrNull(trim(BOTH '"' FROM JSONExtractRaw(doc, 'lng'))),
    col_id Nullable(UInt32) DEFAULT toUInt32OrNull(trim(BOTH '"' FROM JSONExtractRaw(doc, 'col_id'))),
    penetration Nullable(Float64) DEFAULT toFloat64OrNull(trim(BOTH '"' FROM JSONExtractRaw(doc, 'penetration'))) COMMENT 'Metres',
    cored Nullable(Float64) DEFAULT toFloat64OrNull(trim(BOTH '"' FROM JSONExtractRaw(doc, 'cored'))) COMMENT 'Metres',
    recovered Nullable(Float64) DEFAULT toFloat64OrNull(trim(BOTH '"' FROM JSONExtractRaw(doc, 'recovered'))) COMMENT 'Metres',
    cores Nullable(UInt32) DEFAULT toUInt32OrNull(trim(BOTH '"' FROM JSONExtractRaw(doc, 'cores'))),
    date_started String DEFAULT JSONExtractString(doc, 'date_started') COMMENT 'As given: M/D/YY H:MM',
    doc String CODEC(ZSTD(3)) COMMENT 'The record exactly as the API returned it, JSON. Every typed column above is derived from it; fields not broken out - nested lithology proportions, references, attributes - are here: JSONExtract(doc, ''lith'', ''Array(JSON)'')'
)
ENGINE = MergeTree
ORDER BY (epoch, leg, site, hole)
SETTINGS disk = 'datasets', refresh_parts_interval = 21600;

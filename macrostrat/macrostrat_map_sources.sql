-- Macrostrat map sources: the published geologic maps behind macrostrat_map_polygons - USGS, state
-- surveys, national surveys, global compilations - with scale (tiny, small, medium, large), feature
-- count and citation. From /api/v2/defs/sources?all. Each map keeps its own terms; Macrostrat
-- redistributes them under CC BY 4.0 with attribution to the source, so cite the map as well.
--
-- The typed columns are DEFAULT expressions over doc, so they are filled from it at insert time
-- and the record itself stays whole. Macrostrat's JSON gives some numbers as strings ("34.85300")
-- and others as numbers; the expressions read both. License CC BY 4.0: cite Peters, S.E. et al.,
-- Macrostrat: a platform for geological data integration and deep-time research (macrostrat.org).
ATTACH TABLE datasets.macrostrat_map_sources UUID '35e98f77-8163-5241-a579-1aa0afc0bad7'
(
    source_id UInt32 DEFAULT ifNull(toUInt32OrNull(trim(BOTH '"' FROM JSONExtractRaw(doc, 'source_id'))), 0),
    name String DEFAULT JSONExtractString(doc, 'name'),
    scale LowCardinality(String) DEFAULT JSONExtractString(doc, 'scale') COMMENT 'tiny, small, medium or large',
    features Nullable(UInt32) DEFAULT toUInt32OrNull(trim(BOTH '"' FROM JSONExtractRaw(doc, 'features'))) COMMENT 'Polygons Macrostrat counts for the source',
    area Nullable(Float64) DEFAULT toFloat64OrNull(trim(BOTH '"' FROM JSONExtractRaw(doc, 'area'))) COMMENT 'km2',
    ref_title String DEFAULT JSONExtractString(doc, 'ref_title'),
    authors String DEFAULT JSONExtractString(doc, 'authors'),
    ref_year String DEFAULT JSONExtractString(doc, 'ref_year'),
    ref_source String DEFAULT JSONExtractString(doc, 'ref_source'),
    isbn_doi String DEFAULT JSONExtractString(doc, 'isbn_doi'),
    url String DEFAULT JSONExtractString(doc, 'url'),
    doc String CODEC(ZSTD(3)) COMMENT 'The record exactly as the API returned it, JSON. Every typed column above is derived from it; fields not broken out - nested lithology proportions, references, attributes - are here: JSONExtract(doc, ''lith'', ''Array(JSON)'')'
)
ENGINE = MergeTree
ORDER BY (source_id)
SETTINGS disk = 'datasets', refresh_parts_interval = 21600;

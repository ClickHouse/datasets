-- The 49 million Commons pages that carry a coordinate.
--
-- Most are photographs with a {{Location}} template, which is where the camera was standing;
-- some are {{Object location}}, which is where the thing photographed is. MediaWiki does not
-- distinguish them here, so a point is "somewhere near the subject" and not more.
--
-- `primary` marks the page's main coordinate where it has several. `globe` is almost always
-- `earth`, but Commons holds photographs of Mars and the Moon with coordinates on those bodies
-- and they will otherwise plot in the Atlantic.
ATTACH TABLE datasets.commons_geotags UUID '2bc3800e-55a0-5aa3-97d1-6cc17fcd5766'
(
    page_id UInt64,
    latitude Nullable(Float64),
    longitude Nullable(Float64),
    globe LowCardinality(String) COMMENT 'earth, mars, moon, ...',
    is_primary Bool COMMENT 'The page main coordinate, where it has more than one',
    type LowCardinality(String) COMMENT 'The {{Coord}} type parameter: landmark, city, mountain, ...',
    name String COMMENT 'A label given with the coordinate',
    country LowCardinality(String) COMMENT 'ISO 3166-1 alpha-2, where the template supplied one',
    region LowCardinality(String),
    dim Nullable(Int32) COMMENT 'The size of the thing in metres, used to choose a zoom level'
)
ENGINE = MergeTree
ORDER BY page_id
SETTINGS disk = 'datasets', refresh_parts_interval = 86400;

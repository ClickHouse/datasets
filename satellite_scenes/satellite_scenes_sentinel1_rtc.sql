-- Every Sentinel-1 scene Microsoft Planetary Computer has radiometrically terrain corrected, since
-- 2014: GRD scenes of satellite_scenes_sentinel1_grd processed by Catalyst into gamma-nought
-- backscatter on a UTM grid at 10 m, so that a slope facing the radar no longer looks brighter
-- than one facing away. ~3 million scenes.
--
-- Same columns as satellite_scenes_sentinel1_grd, and the same meanings. Here proj_epsg, _bbox,
-- _shape and _transform are always set, because the RTC product is gridded (proj_centroid is
-- not); id is the GRD id with the checksum replaced by '_rtc'.
--
-- assets maps 'vv', 'vh' (or 'hh', 'hv'), 'tilejson' and 'rendered_preview' to their hrefs; the
-- backscatter files are Cloud Optimized GeoTIFFs on Azure Blob Storage that need a Planetary
-- Computer SAS token. Planetary Computer says this collection's token needs a (free) account; an
-- anonymous one read a 2014 scene's VV file on 2026-11-27. The collection is licensed CC BY 4.0,
-- unlike the rest of this dataset - see the README.
ATTACH TABLE datasets.satellite_scenes_sentinel1_rtc UUID '09ad3dc5-3c0d-56d6-b805-b056ac4a5094'
(
    id String CODEC(ZSTD(3)),                                      -- STAC item id: the ESA product name without its checksum
    datetime DateTime64(6, 'UTC'),                  -- the middle of the slice
    start_datetime DateTime64(6, 'UTC'),
    end_datetime DateTime64(6, 'UTC'),
    platform LowCardinality(String),                -- SENTINEL-1A .. -1D, upper-cased (the source switched to lower case in 2025)
    constellation LowCardinality(String),
    platform_international_designator LowCardinality(String), -- sat:platform_international_designator; '0000-000A' in early 1A scenes
    instrument_mode LowCardinality(String),         -- sar:instrument_mode: IW, EW, SM, WV
    product_type LowCardinality(String),            -- sar:product_type
    resolution LowCardinality(String),              -- s1:resolution: full, high or medium
    polarizations Array(LowCardinality(String)),    -- sar:polarizations, e.g. ['VV', 'VH']
    orbit_state LowCardinality(String),             -- sat:orbit_state: ascending or descending
    relative_orbit UInt16,                          -- sat:relative_orbit, 1..175: the track, repeated every 12 days per satellite
    absolute_orbit UInt32,                          -- sat:absolute_orbit
    datatake_id UInt32,                             -- s1:datatake_id
    slice_number Nullable(UInt16),                  -- s1:slice_number
    total_slices Nullable(UInt16),                  -- s1:total_slices
    orbit_source LowCardinality(String),            -- s1:orbit_source: PREORB, RESORB, POEORB
    product_timeliness LowCardinality(String),      -- s1:product_timeliness
    processing_level LowCardinality(String),        -- s1:processing_level
    instrument_configuration_id UInt16,             -- s1:instrument_configuration_ID
    processing_datetime Nullable(DateTime64(6, 'UTC')), -- s1:processing_datetime; recent scenes only
    product_identifier Nullable(String) CODEC(ZSTD(3)),            -- s1:product_identifier, the full ESA name; recent scenes only
    frequency_band LowCardinality(String),          -- sar:frequency_band, C
    center_frequency Float64,                       -- sar:center_frequency, GHz
    observation_direction LowCardinality(String),   -- sar:observation_direction
    looks_range UInt8,                              -- sar:looks_range
    looks_azimuth UInt8,                            -- sar:looks_azimuth
    looks_equivalent_number Float64,                -- sar:looks_equivalent_number
    resolution_range Float32,                       -- sar:resolution_range, metres
    resolution_azimuth Float32,                     -- sar:resolution_azimuth, metres
    pixel_spacing_range Float32,                    -- sar:pixel_spacing_range, metres
    pixel_spacing_azimuth Float32,                  -- sar:pixel_spacing_azimuth, metres
    shape Array(UInt32),                            -- s1:shape, [columns, rows] of the product
    proj_epsg UInt32,                               -- proj:epsg, the UTM zone of the grid
    proj_bbox Array(Float64),                       -- proj:bbox, metres in proj_epsg
    proj_shape Array(UInt32),                       -- proj:shape
    proj_transform Array(Float64),                  -- proj:transform
    proj_centroid_lat Nullable(Float64),            -- proj:centroid.lat
    proj_centroid_lon Nullable(Float64),            -- proj:centroid.lon
    footprint MultiPolygon CODEC(ZSTD(3)),                         -- lon/lat; one that crosses the antimeridian is split in two
    footprint_type LowCardinality(String),          -- what the source had: Polygon or MultiPolygon
    west Float64,                                   -- bbox, degrees; -180..180 for a scene split at the antimeridian
    south Float64,
    east Float64,
    north Float64,
    assets Map(LowCardinality(String), String) CODEC(ZSTD(3)),     -- asset key -> href
    source_file LowCardinality(String),             -- the export file this row came from (satellite_scenes_files.file)
    exported_at DateTime,                           -- that file's Last-Modified; the ReplacingMergeTree version
    INDEX idx_west west TYPE minmax GRANULARITY 1,
    INDEX idx_east east TYPE minmax GRANULARITY 1,
    INDEX idx_south south TYPE minmax GRANULARITY 1,
    INDEX idx_north north TYPE minmax GRANULARITY 1
)
ENGINE = ReplacingMergeTree(exported_at)
ORDER BY (relative_orbit, orbit_state, datetime, id)
SETTINGS disk = 'datasets', refresh_parts_interval = 86400;

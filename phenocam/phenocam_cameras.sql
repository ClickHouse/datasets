-- PhenoCam: the camera sites, as the network's API describes them.
--
-- One row per site the API lists - 1,092 as of 2026-11. That is not every site with images:
-- 84 more are in phenocam_images and phenocam_daily_counts but not in this list, mostly early
-- or short-lived cameras the network no longer advertises. Their images are public all the
-- same and are loaded; they just have no location or vegetation type here.
--
--     -- Where the cameras are, and what they look at.
--     SELECT primary_veg_type, count(), round(avg(lat), 1) FROM datasets.phenocam_cameras
--     GROUP BY ALL ORDER BY 2 DESC
--
-- The contact names and e-mail addresses the API carries are left out: they are people, not
-- cameras. Everything else is as served. The vegetation codes are PhenoCam's own (DB deciduous
-- broadleaf, EN evergreen needleleaf, GR grassland, AG agriculture, SH shrub, TN tundra, WL
-- wetland, ...); `site_type` I is a site with the full protocol, II partial, III anything else.
ATTACH TABLE datasets.phenocam_cameras UUID '3b9370fa-db28-5094-a674-5418805f1490'
(
    site LowCardinality(String),
    lat Float64,
    lon Float64,
    elevation_m Nullable(Int32),
    active Bool,
    utc_offset Int8 COMMENT 'Hours east of UTC of the site''s local standard time',
    date_first Nullable(Date32),
    date_last Nullable(Date32),
    infrared Bool COMMENT 'The camera also takes near-infrared exposures',
    site_description String,
    site_type LowCardinality(String),
    site_group LowCardinality(String),
    camera_description LowCardinality(String),
    camera_orientation LowCardinality(String),
    flux_data Bool,
    flux_sitenames String,
    dominant_species String,
    primary_veg_type LowCardinality(String),
    secondary_veg_type LowCardinality(String),
    site_meteorology Bool,
    mat_site Nullable(Float32) COMMENT 'Mean annual temperature, C, measured at the site',
    map_site Nullable(Float32) COMMENT 'Mean annual precipitation, mm, measured at the site',
    mat_daymet Nullable(Float32),
    map_daymet Nullable(Float32),
    mat_worldclim Nullable(Float32),
    map_worldclim Nullable(Float32),
    koeppen_geiger LowCardinality(String),
    ecoregion Nullable(UInt16),
    landcover_igbp Nullable(UInt8),
    site_acknowledgements String COMMENT 'The credit the site asks for when its images are used',
    modified Nullable(DateTime64(3, 'UTC'))
)
ENGINE = MergeTree
ORDER BY site
SETTINGS disk = 'datasets', refresh_parts_interval = 3600;

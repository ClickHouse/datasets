-- GM-SEUS projects: 20,565 ground-mounted solar plants in the contiguous United States, 265 GW DC.
--
-- A project is one installation: its arrays plus fencing and setbacks. Built by Michigan State
-- University from USPVDB, OpenStreetMap, TransitionZero and a dozen other sources, plus their own
-- extraction from aerial imagery. CC BY 4.0; see the README for the terms of individual sources.
--
--     -- Solar capacity by the year it was installed.
--     SELECT install_year, count() AS projects, round(sum(capacity_mw_dc) / 1000, 1) AS gw_dc
--     FROM datasets.gmseus_projects GROUP BY install_year ORDER BY install_year
--
-- Capacity here is the project total. The arrays of a project share it out between them, so sum one
-- table or the other, never a join of the two. The source writes a missing number as -9999, which is
-- NULL here.
ATTACH TABLE datasets.gmseus_projects UUID '794b4c57-4750-57cb-99eb-4ddad7b4bb0a'
(
    project_id UInt32 COMMENT 'Unique within a release; not stable between releases',
    name String COMMENT 'Empty for two projects in three',
    source LowCardinality(String) COMMENT 'Where the boundary came from; it also decides the licence, see the README',
    source_confidence LowCardinality(String) COMMENT 'Confidence in the boundary: high, medium or low',
    native_id String COMMENT 'Id in that source, or unknown',
    arrays UInt32 COMMENT 'Arrays in the project',
    inverters UInt32 COMMENT 'Inverters mapped within 40 m; 0 usually means not mapped',
    project_area_m2 UInt32 COMMENT 'Land inside the project boundary',
    array_area_m2 UInt32 COMMENT 'Sum over the arrays: panel rows and the gaps between them',
    panel_row_area_m2 UInt32 COMMENT 'Sum over the arrays: the panels themselves, estimated where no row was detected',
    panel_rows UInt32 COMMENT 'Panel rows mapped; 0 where none was detected',
    modules Nullable(UInt32) COMMENT 'Estimated number of solar modules',
    install_year UInt16 COMMENT 'Reported where a source reports it, otherwise estimated from Landsat',
    capacity_mw_dc Float64 COMMENT 'Peak DC capacity, MW (thermal MW for csp); the estimate where no source reports it',
    capacity_mw_dc_estimated Float64 COMMENT 'Peak DC capacity estimated from the panel area alone, MW',
    capacity_mw_ac Float64 COMMENT 'AC capacity, MW; the estimate where no source reports it',
    capacity_mw_ac_estimated Float64 COMMENT 'AC capacity estimated from DC capacity, MW',
    module_type LowCardinality(String) COMMENT 'c-si, cdte, cigs, a-si, thin-film, thin-film-other or csp; c-si is also the default when unreported',
    module_config LowCardinality(String) COMMENT 'Modules deep across the short edge of a row: 1P, 2P, 3P+ or unknown',
    initial_efficiency Nullable(Float64) COMMENT 'Module efficiency when new, 0 to 1, from the module type and year',
    ground_cover_ratio_area Float64 COMMENT 'GCR1, packing factor: panel_row_area_m2 / array_area_m2',
    ground_cover_ratio_pitch Float64 COMMENT 'GCR2: row width / (row width + row spacing)',
    mount LowCardinality(String) COMMENT 'fixed_axis, single_axis, dual_axis, unknown, or mixed_ and the initials of the mounts',
    tilt_deg Nullable(Float64) COMMENT 'Tilt of fixed rows above horizontal; mostly the estimate, see the README',
    tilt_estimated_deg Nullable(Float64) COMMENT 'Tilt estimated from latitude alone; about 12 degrees too steep in v3.0',
    row_azimuth_deg Nullable(Float64) COMMENT 'The way the rows face, degrees from north, across the long edge: near 180 for fixed rows, near 90 or 270 for trackers',
    row_length_m Nullable(Float64) COMMENT 'Typical long edge of a row',
    row_width_m Nullable(Float64) COMMENT 'Typical short edge of a row',
    row_spacing_m Nullable(Float64) COMMENT 'Typical gap between neighbouring rows',
    ground_cover LowCardinality(String) COMMENT 'vegetation (agrivoltaic), impervious (parking lot) or unknown',
    storage LowCardinality(String) COMMENT 'Yes where battery storage is reported, otherwise Unknown',
    storage_technology LowCardinality(String) COMMENT 'As reported, so the same chemistry is spelled several ways',
    storage_mw Nullable(Float64) COMMENT 'Storage power, MW',
    storage_mwh Nullable(Float64) COMMENT 'Storage energy, MWh',
    storage_install_year Nullable(UInt16),
    state LowCardinality(String) COMMENT 'Postal abbreviation, derived from county_fips',
    county_fips LowCardinality(String) COMMENT 'Five-digit county FIPS code: STATEFP and COUNTYFP joined',
    version LowCardinality(String) COMMENT 'GM-SEUS release',
    longitude Float64 COMMENT 'Centroid, as published',
    latitude Float64 COMMENT 'Centroid, as published',
    -- WGS 84 longitude/latitude, rounded to 7 decimals (a centimetre). Outer rings are clockwise and
    -- holes counter-clockwise, so areaSpherical is positive.
    geometry MultiPolygon
)
ENGINE = MergeTree
ORDER BY project_id
SETTINGS disk = 'datasets', refresh_parts_interval = 86400;

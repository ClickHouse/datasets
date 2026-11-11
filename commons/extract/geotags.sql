-- The GeoData extension's `geo_tags` table: coordinates parsed out of {{Location}} templates.
SELECT gt_page_id AS page_id,
       toFloat64OrNull(toString(gt_lat)) AS latitude,
       toFloat64OrNull(toString(gt_lon)) AS longitude,
       gt_globe AS globe,
       gt_primary != 0 AS is_primary,
       ifNull(gt_type, '') AS type,
       ifNull(gt_name, '') AS name,
       ifNull(gt_country, '') AS country,
       ifNull(gt_region, '') AS region,
       gt_dim AS dim
FROM file('__FILE__', MySQLDump)

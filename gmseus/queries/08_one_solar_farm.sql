-- One solar farm drawn from its panel rows: the project with the most of them.
-- Every pixel that is the centre of a row is lit, and trackers are blue, fixed rows orange.
WITH 1000 AS size,
     (SELECT project_id FROM gmseus_projects ORDER BY panel_rows DESC LIMIT 1) AS project,
     (SELECT (min(mercator_x), max(mercator_x), min(mercator_y), max(mercator_y)) FROM gmseus_panel_rows
      WHERE array_id IN (SELECT array_id FROM gmseus_arrays WHERE project_id = project)) AS box,
     greatest(box.2 - box.1, box.4 - box.3) + 1 AS span
SELECT toUInt16(intDiv((mercator_x - box.1) * size, span)) AS x,
       toUInt16(intDiv((mercator_y - box.3) * size, span)) AS y,
       if(any(mount) = 'single_axis', 90, 255)::UInt8 AS r,
       170::UInt8 AS g,
       if(any(mount) = 'single_axis', 255, 60)::UInt8 AS b
FROM gmseus_panel_rows
WHERE array_id IN (SELECT array_id FROM gmseus_arrays WHERE project_id = project)
GROUP BY x, y
SETTINGS output_format_image_width = 1000, output_format_image_height = 1000
FORMAT PNG;

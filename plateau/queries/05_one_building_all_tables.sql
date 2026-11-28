-- Everything PLATEAU knows about one building, from all five tables.
--
-- The tables join on (dataset_id, gml_id). This takes the tallest building in Osaka and
-- gathers its footprint attributes, its survey details, where its data came from, and every
-- hazard zone it is in.
WITH (SELECT (dataset_id, gml_id) FROM plateau_buildings
      WHERE city_code LIKE '271%' AND measured_height IS NOT NULL
      ORDER BY measured_height DESC LIMIT 1) AS k
SELECT b.gml_name, b.city, b.usage, b.measured_height, b.storeys_above_ground, b.year_of_construction,
       round(b.cal_area_m2) AS footprint_m2,
       d.building_structure_type, d.total_floor_area, d.detail_usage, d.districts_and_zones_type,
       q.src_scale, q.lod1_height_type,
       (SELECT groupArray((hazard, description, rank, depth)) FROM plateau_building_risks
        WHERE (dataset_id, gml_id) = k) AS hazards
FROM plateau_buildings AS b
LEFT JOIN plateau_building_details AS d ON d.dataset_id = b.dataset_id AND d.gml_id = b.gml_id
LEFT JOIN plateau_building_data_quality AS q ON q.dataset_id = b.dataset_id AND q.gml_id = b.gml_id
WHERE (b.dataset_id, b.gml_id) = k
FORMAT Vertical;

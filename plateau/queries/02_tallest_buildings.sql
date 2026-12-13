-- The tallest buildings PLATEAU has measured.
--
-- `measured_height` is from the survey (aerial laser or photogrammetry); `cal_height_m` is the
-- span of the 3D model, which FLATEAU computed. They mostly agree, and the list shows where
-- they do not: Tokyo Skytree is 634 m but measured at 355.5 m over a model of its 28 m base,
-- and a primary school in Chuo ward is measured at 235 m over a 107 m model. A border building
-- appears in each neighbouring municipality's dataset, so LIMIT 1 BY gml_id keeps one copy.
SELECT gml_name,
       city,
       round(measured_height, 1) AS height_m,
       storeys_above_ground AS storeys,
       year_of_construction AS built,
       round(cal_area_m2) AS footprint_m2,
       round(lat, 5) AS lat,
       round(lon, 5) AS lon
FROM plateau_buildings
WHERE measured_height IS NOT NULL AND measured_height < 400
ORDER BY measured_height DESC
LIMIT 1 BY gml_id
LIMIT 1000;

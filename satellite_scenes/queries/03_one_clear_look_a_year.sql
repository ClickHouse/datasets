-- A time-lapse: the clearest Sentinel-2 look at one tile in each year, with the URL of its
-- true-colour image. Tile 40RCN holds Palm Jumeirah; the sort key starts with the tile, so this
-- reads one tile's rows and nothing else.
--
-- Clearest is by the tile's own cloud_cover, ranked among the looks that cover most of the tile
-- (nodata_pixel_percentage < 10): a scene at the edge of the swath can be cloud-free because it
-- is nearly empty. The href needs a Planetary Computer SAS token appended to be read - see the
-- README.
--
-- The minimum is aliased `min_cloud_cover`, not `cloud_cover`: an alias shadows the column of the
-- same name everywhere in the SELECT, and argMin(..., cloud_cover) would then be an aggregate
-- inside an aggregate.
SELECT toYear(datetime) AS year,
       count() AS looks,
       argMin(datetime, cloud_cover) AS clearest,
       round(min(cloud_cover), 2) AS min_cloud_cover,
       argMin(assets['visual'], cloud_cover) AS true_colour
FROM satellite_scenes_sentinel2_l2a
WHERE mgrs_tile = '40RCN' AND nodata_pixel_percentage < 10
GROUP BY year
ORDER BY year;

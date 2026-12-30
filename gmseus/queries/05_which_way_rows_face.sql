-- The way 5.4 million panel rows face, in steps of 10 degrees from north.
-- Fixed rows face south (180). Trackers run north to south and turn from east to west, so they are
-- near 90 or 270; which of the two is an accident of the measurement.
SELECT mount,
       floor(azimuth_deg / 10) * 10 AS azimuth_from,
       count() AS panel_rows,
       round(sum(area_m2) / 1e6, 2) AS km2,
       round(median(length_m), 1) AS median_length_m,
       round(median(width_m), 2) AS median_width_m
FROM gmseus_panel_rows
GROUP BY mount, azimuth_from
ORDER BY mount, azimuth_from;

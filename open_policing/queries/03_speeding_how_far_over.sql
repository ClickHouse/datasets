-- How far over the limit drivers were when they were stopped for speeding, where the agency
-- recorded both the speed and the posted limit.
--
-- The distribution is not smooth: stops pile up on round numbers over the limit - in Mississippi
-- 15 mph over is nearly twice as common as 14 or 16, and 5 three times 4 or 6 - the trace of
-- officers writing down a round speed rather than the one on the radar, or choosing what to write
-- with the fine in mind.
SELECT
    location_id,
    speed - posted_speed AS mph_over,
    count() AS stops,
    bar(stops, 0, max(stops) OVER (PARTITION BY location_id), 40) AS chart
FROM open_policing_stops
WHERE speed IS NOT NULL AND posted_speed IS NOT NULL AND posted_speed > 0
  AND speed > posted_speed AND speed - posted_speed <= 40
GROUP BY location_id, mph_over
ORDER BY location_id, mph_over;

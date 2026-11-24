-- The camera's own light meter: exposure through the day, summer against winter.
--
-- `exposure` is parsed from the settings file stored beside every image since the StarDot
-- cameras came in (older images have no settings file and a NULL here). It is the camera's
-- automatic exposure, so it is a light meter of sorts: long at dawn and dusk, short at noon,
-- and longer all day in December. local_time is local STANDARD time, so solar noon sits near
-- 12:00 all year instead of jumping an hour in summer.
SELECT
    toHour(local_time) AS hour,
    round(avgIf(exposure, toMonth(local_time) = 6)) AS june,
    round(avgIf(exposure, toMonth(local_time) = 12)) AS december
FROM phenocam_images
WHERE site = 'harvard' AND NOT infrared AND exposure IS NOT NULL
  AND toYear(local_time) = 2021
GROUP BY hour
ORDER BY hour;

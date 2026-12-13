-- The cameras that have watched the longest, and what they watch.
--
-- Twenty years of the same view every half hour is what makes this network unusual; most
-- webcam archives are weeks deep. The vegetation type comes from the cameras table, so the 84
-- sites the API no longer lists show up with an empty one.
SELECT
    i.site,
    c.primary_veg_type AS veg,
    c.site_description,
    min(i.local_time) AS first,
    max(i.local_time) AS last,
    round(dateDiff('day', first, last) / 365.25, 1) AS years,
    count() AS images
FROM phenocam_images AS i
LEFT JOIN phenocam_cameras AS c ON c.site = i.site
WHERE NOT i.infrared
GROUP BY i.site, veg, c.site_description
ORDER BY years DESC
LIMIT 1000;

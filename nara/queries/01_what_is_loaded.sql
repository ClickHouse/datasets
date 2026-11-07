-- The shape of the archive: 554 record groups holding 34 million descriptions.
--
-- The hierarchy narrows sharply at the top and then explodes. A record group is a whole
-- agency's output; a series is a filing system within it; a file unit is a folder or a box;
-- an item is one document, photograph or reel. Only the bottom two levels are ever digitised,
-- because the others are containers rather than things.
SELECT level_of_description,
       count() AS descriptions,
       countIf(digital_objects > 0) AS with_scans,
       sum(digital_objects) AS scans,
       round(100 * countIf(access_restriction LIKE 'Restricted%') / count(), 2) AS pct_restricted
FROM nara_descriptions
GROUP BY level_of_description
ORDER BY descriptions DESC;

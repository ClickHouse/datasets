-- Finding records by what they are about.
--
-- `title` and `scope_and_content` are the archivists' own words. This is how you would
-- actually use the catalogue: pick a subject, see which agencies hold anything on it, and
-- find out whether it has been scanned before planning a trip to College Park.
SELECT record_group,
       any(record_group_title) AS agency,
       count() AS descriptions,
       countIf(digital_objects > 0) AS digitised,
       min(start_date) AS earliest
FROM nara_descriptions
WHERE (positionCaseInsensitive(title, 'tuskegee') > 0
    OR positionCaseInsensitive(scope_and_content, 'tuskegee') > 0)
  AND record_group > 0
GROUP BY record_group
ORDER BY descriptions DESC
LIMIT 1000;

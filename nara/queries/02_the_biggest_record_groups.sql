-- Which parts of the United States government generated the most paper.
--
-- The answer is the army, twice over, and the courts. Record group 94 is the Adjutant
-- General's Office — the army's own administration, which has been filing since 1775 — and
-- 109 is the captured Confederate records. 21 is the federal district courts.
--
-- `digitised` is the column that varies most: a record group of index cards gets scanned
-- wholesale, a record group of bulky case files does not.
SELECT record_group,
       any(record_group_title) AS title,
       count() AS descriptions,
       uniqExactIf(series_title, series_title != '') AS series,
       countIf(digital_objects > 0) AS digitised,
       round(100 * countIf(digital_objects > 0) / count(), 1) AS pct_digitised
FROM nara_descriptions
WHERE record_group > 0
GROUP BY record_group
ORDER BY descriptions DESC
LIMIT 25;

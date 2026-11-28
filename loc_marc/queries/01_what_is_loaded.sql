-- What is in the 2016 retrospective: records per collection and type, and the span of years.
--
-- record_type is MARC leader position 06 - a for printed language material, c and d music scores,
-- e and f maps, g projected media, i and j sound recordings, k still images, m computer files.
SELECT
    collection,
    record_type,
    count() AS records,
    countIf(record_status = 'd') AS deleted,
    minIf(year, year >= 1000) AS earliest,
    quantileExact(0.5)(year) AS median_year,
    max(latest_transaction) AS last_changed
FROM loc_marc_bibliographic
GROUP BY collection, record_type
HAVING records >= 1000
ORDER BY collection, records DESC;

-- What is in the index: 3.5 million LEIs by whether the entity still exists and whether its record
-- is kept current, from the golden copy named in publish_date.
--
-- ACTIVE/LAPSED is the large surprise: about a third of the entities that still exist stopped
-- paying for the annual renewal of their LEI, so their name and address are as of the last time
-- they did. RETIRED means the entity is gone (merged, dissolved); DUPLICATE and ANNULLED records
-- were issued in error. 'NULL' is a literal value of the source for records that never had a
-- status.
SELECT
    entity_status,
    registration_status,
    count() AS leis,
    round(100 * leis / sum(leis) OVER (), 1) AS pct,
    min(initial_registration_date)::Date AS first_issued,
    any(publish_date) AS golden_copy
FROM gleif_lei
GROUP BY entity_status, registration_status
ORDER BY leis DESC;

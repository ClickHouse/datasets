-- MongoDB's extended JSON keeps types as wrapper objects: {"$oid": ...}, {"$numberInt": ...},
-- {"$date": ...}. They survive the load intact, which is what makes this a faithful copy.
SELECT
    collection,
    countIf(data.`_id`.`$oid` IS NOT NULL) AS with_oid,
    countIf(data.`_id`.`$numberInt` IS NOT NULL) AS with_numberint,
    count() AS documents
FROM mongodb_samples
GROUP BY collection
ORDER BY documents DESC
LIMIT 20;

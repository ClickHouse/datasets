-- What is in here: the seven sample databases and their collections.
SELECT database, collection, count() AS documents
FROM mongodb_samples
GROUP BY database, collection
ORDER BY database, documents DESC;

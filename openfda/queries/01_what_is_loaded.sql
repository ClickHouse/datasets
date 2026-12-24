-- What is loaded: every endpoint of openFDA, with the export the tables hold now.
SELECT
    endpoint,
    argMax(export_date, loaded_at) AS exported,
    max(loaded_at) AS loaded,
    count() AS files,
    sum(records) AS records
FROM openfda_files
WHERE (endpoint, loaded_at) IN (SELECT endpoint, max(loaded_at) FROM openfda_files GROUP BY endpoint)
GROUP BY endpoint
ORDER BY records DESC;

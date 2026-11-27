-- What the archive holds that you cannot download. Runs by status and visibility: suppressed and
-- withdrawn data, and the controlled-access data (mostly human) that needs a dbGaP application.
SELECT
    status,
    visibility,
    count() AS runs,
    formatReadableQuantity(sum(bases)) AS bases
FROM datasets.sra_accessions
WHERE type = 'RUN'
GROUP BY status, visibility
ORDER BY runs DESC;

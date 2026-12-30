-- How the sessions went, by model, where the contributor said so.
--
-- Contributors choose what to share and how to judge it, so this does not compare the models.
SELECT
    model,
    countIf(outcome = 'worked') AS worked,
    countIf(outcome = 'partly') AS partly,
    countIf(outcome = 'failed') AS failed,
    round(worked / count(), 3) AS worked_share,
    round(quantile(0.5)(steps)) AS median_steps
FROM commontraces
WHERE outcome != 'unsure' AND model != ''
GROUP BY model
HAVING count() >= 10
ORDER BY count() DESC;

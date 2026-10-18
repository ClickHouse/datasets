-- The working day at Enron, by hour, split between the normal years and the collapse. The
-- interesting part is the tail: how much of the traffic happens after 8pm, and whether that
-- changed once the company was in trouble.
SELECT toHour(date) AS hour_utc,
       countIf(toYear(date) IN (1999, 2000)) AS before,
       countIf(toYear(date) = 2001) AS during_2001,
       round(100.0 * countIf(toYear(date) = 2001) / sum(countIf(toYear(date) = 2001)) OVER (), 1) AS pct_2001
FROM enron_emails
WHERE date >= '1999-01-01' AND date < '2002-01-01'
GROUP BY hour_utc
ORDER BY hour_utc;

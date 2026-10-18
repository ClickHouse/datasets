-- How long after its period end a company files, by filer status. The SEC's deadlines are 60,
-- 75 and 90 days depending on size, and the distribution shows them: everyone files just before
-- the line.
SELECT afs,
       count() AS filings,
       round(median(dateDiff('day', period, filed))) AS median_days,
       round(quantile(0.9)(dateDiff('day', period, filed))) AS p90_days
FROM sec_financials_submissions
WHERE form = '10-K' AND period > toDate('1970-01-01') AND filed > period
  AND dateDiff('day', period, filed) BETWEEN 1 AND 365
GROUP BY afs
ORDER BY median_days;

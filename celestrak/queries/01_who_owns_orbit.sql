-- Who is actually up there. Payloads only, still in orbit, by the state or organisation that
-- launched them - which since about 2019 is mostly one answer.
SELECT
    owner,
    count() AS payloads,
    round(100 * count() / sum(count()) OVER (), 1) AS pct,
    bar(count(), 0, 10000, 40) AS chart
FROM celestrak_satcat
WHERE object_type = 'PAY' AND decay_date = toDate32('1970-01-01')
GROUP BY owner ORDER BY payloads DESC LIMIT 1000;

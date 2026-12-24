-- How long after a message is posted it gets forwarded into another chat, by year.
--
-- The delay is the time between the original and the forward, both in UTC. Forwards are not judged by
-- the classifier, so this cannot be split by conspiracy content.
SELECT
    toYear(posting_date) AS year,
    chat_type AS forwarded_into,
    count() AS forwards,
    round(quantile(0.25)(dateDiff('second', fwd_posting_date, posting_date)) / 3600, 2) AS hours_p25,
    round(quantile(0.5)(dateDiff('second', fwd_posting_date, posting_date)) / 3600, 2) AS hours_median,
    round(quantile(0.75)(dateDiff('second', fwd_posting_date, posting_date)) / 3600, 2) AS hours_p75,
    round(100 * countIf(dateDiff('second', fwd_posting_date, posting_date) < 3600) / forwards, 1) AS percent_within_an_hour
FROM schwurbelarchiv
WHERE NOT is_duplicate AND fwd_posting_date IS NOT NULL AND posting_date >= fwd_posting_date
GROUP BY year, forwarded_into
ORDER BY year, forwarded_into;

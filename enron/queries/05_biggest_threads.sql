-- The subjects that generated the most mail, by distinct message rather than by file.
SELECT subject,
       uniqExact((date, `from`, cityHash64(body))) AS messages,
       uniqExact(`from`) AS senders,
       min(date)::Date AS first,
       max(date)::Date AS last
FROM enron_emails
WHERE subject != ''
GROUP BY subject
ORDER BY messages DESC
LIMIT 1000;

-- The corpus: mailboxes, how much each holds, and over what period.
SELECT employee,
       count() AS files,
       uniqExact(folder) AS folders,
       uniqExact((date, `from`, subject, cityHash64(body))) AS distinct_messages,
       min(date)::Date AS first,
       max(date)::Date AS last
FROM enron_emails
GROUP BY employee
ORDER BY files DESC
LIMIT 25;

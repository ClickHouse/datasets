-- Email traffic month by month as the company failed. Enron restated earnings in October 2001,
-- filed for bankruptcy on 2 December, and the mailboxes keep going into 2002 as the lawyers
-- moved in.
--
-- Deduplicated by content, because the corpus holds about two copies of every message and the
-- raw file count would double the apparent traffic.
SELECT toStartOfMonth(date) AS month,
       uniqExact((date, `from`, subject, cityHash64(body))) AS messages,
       uniqExact(`from`) AS senders
FROM enron_emails
WHERE date >= '1999-01-01' AND date < '2002-07-01'
GROUP BY month
ORDER BY month
FORMAT Chart;

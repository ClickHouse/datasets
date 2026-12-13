-- The internal network: who sent most to whom. One row per (sender, recipient) pair, with the
-- recipient array flattened.
SELECT `from` AS sender,
       recipient,
       count() AS messages
FROM enron_emails
ARRAY JOIN to AS recipient
WHERE endsWith(`from`, '@enron.com') AND endsWith(recipient, '@enron.com')
  AND `from` != recipient
GROUP BY sender, recipient
ORDER BY messages DESC
LIMIT 1000;

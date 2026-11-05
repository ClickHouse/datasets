-- The threads that would not die. Every article carries the ones it replies to in its
-- References header, so the first of them is the root of the thread.
SELECT references[1] AS thread,
       any(spool_group) AS newsgroup,
       count() AS replies,
       uniqExact(`from`) AS people,
       min(date) AS started,
       max(date) AS ended,
       argMin(subject, date) AS subject
FROM usenet_text_articles
WHERE notEmpty(references) AND date > '1990-01-01'
GROUP BY thread
ORDER BY replies DESC
LIMIT 25;

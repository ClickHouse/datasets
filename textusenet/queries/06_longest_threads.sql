-- The longest threads, reconstructed from the References header.
--
-- An article's References is the chain of ancestors back to the root, so the first entry
-- identifies the thread and an article with no References is a thread's opening post. Depth is
-- `length(references)`, which is why the deepest article in a thread is also the last word in
-- the longest argument anyone had in it.
SELECT `references`[1] AS thread,
       any(hierarchy) AS hierarchy,
       any(newsgroup) AS newsgroup,
       count() AS replies,
       max(length(`references`)) AS max_depth,
       uniqExact(`from`) AS participants,
       toDate(min(date)) AS started,
       toDate(max(date)) AS ended
FROM textusenet_articles
WHERE notEmpty(`references`) AND date > '1980-01-01'
GROUP BY thread
ORDER BY replies DESC
LIMIT 1000;

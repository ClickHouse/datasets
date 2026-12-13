-- The threads that ran longest, by the number of posts captured in them.
--
-- /pol/ threads are short by design - the median lasts under an hour before falling off the
-- board - so the ones at the top of this list are the generals: recurring threads with a fixed
-- subject that get recreated as soon as the previous one fills, and the breaking-news threads
-- that filled within minutes.
--
-- `replies` is 4chan's own counter and `posts` is what the collector captured; where they
-- differ, the thread was either still live when it was captured or had posts removed by a
-- moderator in between.
SELECT thread,
       created,
       dateDiff('minute', created, last_post) AS minutes,
       posts,
       replies,
       images,
       round(mean_toxicity, 3) AS mean_toxicity,
       country,
       substring(subject, 1, 60) AS subject
FROM fourchan_pol_threads
ORDER BY posts DESC
LIMIT 1000;

-- The >greentext convention, counted.
--
-- A line beginning with `>` renders green on 4chan and is the board's native form for quoting,
-- narrating and being sarcastic. `>>12345` is different - that is a reply link to another post -
-- so the two have to be told apart, and the difference between them is a measure of how
-- conversational a board is versus how much it tells stories.
--
-- /pol/ and /x/ are heavy on greentext; /adv/, where people ask for advice in plain prose, is
-- the lightest. The reply-link rate is the opposite way round.
SELECT board,
       count() AS posts,
       round(100 * countIf(match(comment, '(^|\n)>[^>]')) / count(), 1) AS pct_greentext,
       round(100 * countIf(position(comment, '>>') > 0) / count(), 1) AS pct_reply_links,
       round(avg(length(comment))) AS mean_length,
       round(100 * countIf(comment = '') / count(), 1) AS pct_no_comment
FROM fourplebs_posts
GROUP BY board
ORDER BY pct_greentext DESC;

-- The posts moderators removed, which 4chan does not keep and this archive does.
--
-- Deletion rates differ by an order of magnitude between boards, and the differences are about
-- moderation policy rather than about content: a board with a janitor who prunes off-topic
-- threads looks far worse than one without.
--
-- The length comparison is the column that surprised me. Deleted posts are *longer* than the
-- ones that survived on most boards - 209 characters against 186 on /x/, 95 against 85 on /sp/
-- - and only on /o/ are they shorter. Whatever these moderators are removing, it is not
-- one-line spam; it is people writing at length.
--
-- 12.4 million posts across the eleven boards, and 4.8 million of them on /pol/.
-- `deleted_posts`, not `deleted`: an alias that repeats the name of the column it is computed
-- from shadows it for everything after, so the avgIf below would be handed its own UInt64 and
-- the query dies with "Illegal type UInt64 ... the last argument is the condition".
SELECT board,
       count() AS posts,
       countIf(deleted) AS deleted_posts,
       round(100 * countIf(deleted) / count(), 2) AS pct_deleted,
       round(avgIf(length(comment), deleted)) AS mean_len_deleted,
       round(avgIf(length(comment), NOT deleted)) AS mean_len_kept,
       round(100 * countIf(deleted AND media_hash != '') / countIf(deleted), 1) AS pct_deleted_with_file
FROM fourplebs_posts
GROUP BY board
ORDER BY pct_deleted DESC;

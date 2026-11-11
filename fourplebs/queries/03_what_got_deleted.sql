-- The posts moderators removed, which 4chan does not keep and this archive does.
--
-- Deletion rates differ by an order of magnitude between boards, and the differences are about
-- moderation policy rather than about content: a board with a janitor who prunes off-topic
-- threads looks far worse than one without.
--
-- The length comparison at the end is the interesting column. Deleted posts are consistently
-- shorter than the ones that survived, which is what you would expect if most deletions are
-- spam, flooding and one-line abuse rather than long-form anything.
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

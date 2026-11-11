-- How long a thread stays on the board before it falls off, by board.
--
-- 4chan is a sliding window: a thread is bumped by each reply and dies when it reaches the last
-- page. `time_expired` is when that happened, so the lifetime is measurable, and the medians are
-- short enough to explain why an archive exists at all.
--
-- The busier the board, the shorter the window - /pol/ pushes threads off in minutes where a
-- slow board holds them for days. That is the same mechanism, not a different one: the window
-- is a fixed number of threads, so its duration is the inverse of the posting rate.
SELECT board,
       count() AS threads,
       round(median(dateDiff('minute', time, time_expired))) AS median_minutes,
       round(quantile(0.9)(dateDiff('minute', time, time_expired))) AS p90_minutes,
       round(quantile(0.99)(dateDiff('minute', time, time_expired))) AS p99_minutes
FROM fourplebs_posts
WHERE op AND time_expired IS NOT NULL AND time_expired > time
GROUP BY board
ORDER BY median_minutes;

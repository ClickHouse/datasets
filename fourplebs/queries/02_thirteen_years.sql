-- Every board, month by month.
--
-- /pol/ is the line that matters and it is not flat: it steps up through 2015 and 2016, peaks
-- around the US presidential election, and never comes back down. The others are mostly steady,
-- which is what an ordinary forum looks like, and the contrast is the point.
--
-- `threads` is counted from the opening posts, so posts-per-thread falls out of the two
-- columns: a board whose posts rise faster than its threads is having longer arguments.
SELECT toStartOfMonth(time) AS month,
       board,
       count() AS posts,
       countIf(op) AS threads,
       countIf(media_hash != '') AS with_file,
       countIf(deleted) AS deleted
FROM fourplebs_posts
WHERE time >= '2013-10-01' AND time < toStartOfMonth(now())
GROUP BY month, board
ORDER BY month, posts DESC
FORMAT Chart
SETTINGS chart_series = 'board', chart_y = 'posts';

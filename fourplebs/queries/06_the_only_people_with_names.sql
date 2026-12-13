-- Tripcodes: the one identity on 4chan that survives leaving a thread.
--
-- A tripcode is a hash of a password the poster types into the name field, so it is
-- self-asserted, unverified and portable - and on a board where everyone is Anonymous, using
-- one is a deliberate act. About one post in a hundred has one.
--
-- The list is mostly tripfags who posted for years, board personalities and a few bots. The
-- span between `first` and `last` is the interesting column: a tripcode that ran for eight
-- years across three boards belonged to somebody who made this a hobby.
SELECT trip,
       count() AS posts,
       uniqExact(board) AS boards,
       uniqExact(name) AS names,
       any(name) AS a_name,
       toDate(min(time)) AS first,
       toDate(max(time)) AS last,
       dateDiff('day', min(time), max(time)) AS days
FROM fourplebs_posts
WHERE trip != ''
GROUP BY trip
ORDER BY posts DESC
LIMIT 1000;

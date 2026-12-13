-- One thread, reconstructed in order: the way the archive is actually read.
--
-- Pick any `thread_num` from `WHERE op` and this is the thread as it stood when it fell off the
-- board - the opening post with its title and image, then every reply in post order, with the
-- ones a moderator deleted still in place and flagged.
--
-- The thread here is the first /pol/ thread of 2017 that ran past five hundred posts. Change
-- the subquery to follow a different one; change `board` to leave /pol/ entirely.
SELECT num,
       time,
       if(op, '[OP]', '') AS op,
       if(deleted, '[deleted]', '') AS removed,
       poster_country AS flag,
       title,
       substring(replaceAll(comment, '\n', ' '), 1, 120) AS comment,
       if(media_hash != '', media_filename, '') AS file
FROM fourplebs_posts
WHERE board = 'pol' AND thread_num = (
    SELECT num FROM fourplebs_posts
    WHERE board = 'pol' AND op AND time >= '2017-01-01' AND time < '2017-01-02'
    ORDER BY num LIMIT 1
)
ORDER BY num
LIMIT 1000;

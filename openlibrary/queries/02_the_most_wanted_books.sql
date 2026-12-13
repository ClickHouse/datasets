-- The books Open Library's readers most want to read, with how many have read them and how they
-- rated them.
--
-- The reading log and the ratings are anonymous rows per book and day. Shelves are as they stand
-- now: a book someone wanted and then read counts once, as Already Read.
SELECT
    w.title,
    r.want_to_read,
    r.already_read,
    r.reading_now,
    s.ratings,
    s.avg_rating
FROM (
    SELECT work,
        countIf(shelf = 'Want to Read') AS want_to_read,
        countIf(shelf = 'Already Read') AS already_read,
        countIf(shelf = 'Currently Reading') AS reading_now
    FROM openlibrary_reading_log GROUP BY work
    ORDER BY want_to_read DESC LIMIT 1000) AS r
LEFT JOIN (SELECT work, count() AS ratings, round(avg(rating), 2) AS avg_rating
           FROM openlibrary_ratings GROUP BY work) AS s ON s.work = r.work
LEFT JOIN openlibrary_works AS w ON w.key = r.work
ORDER BY r.want_to_read DESC;

-- The same people in two releases: ml-1m's users, found again in ml-32m.
--
-- Every release is anonymised on its own, so user 1 of ml-1m and user 1 of ml-32m are
-- unrelated ids. But the ratings themselves are the same events - same film, same stars, same
-- second - and that is enough to link them. Joining on (movie_id, rating, timestamp) and
-- taking, for each ml-1m user, the ml-32m user they share the most ratings with finds 5,759 of
-- the 6,040 with at least 90% of their ratings matched, 3,919 of them with every single one,
-- each to a different ml-32m user.
--
-- So ml-1m's demographics - age bracket, occupation, ZIP code - attach to the ml-32m ratings
-- of those people, years of them after ml-1m was cut. That is worth knowing both as a feature
-- and as a lesson: removing the names was not anonymisation, the ratings were the identifier.
WITH
    pairs AS
    (
        SELECT a.user_id AS u1m, b.user_id AS u32m, count() AS shared
        FROM (SELECT user_id, movie_id, rating, timestamp FROM movielens_ratings WHERE release = 'ml-1m') AS a
        INNER JOIN
        (
            -- ml-1m ends on 2003-02-28; nothing after it can match.
            SELECT user_id, movie_id, rating, timestamp FROM movielens_ratings
            WHERE release = 'ml-32m' AND timestamp < '2003-03-01'
        ) AS b USING (movie_id, rating, timestamp)
        GROUP BY u1m, u32m
    ),
    best AS (SELECT u1m, argMax(u32m, shared) AS u32m, max(shared) AS top FROM pairs GROUP BY u1m),
    totals AS (SELECT user_id AS u1m, count() AS ratings FROM movielens_ratings WHERE release = 'ml-1m' GROUP BY u1m)
SELECT
    count() AS ml1m_users,
    countIf(top >= 0.9 * ratings) AS found,
    countIf(top = ratings) AS every_rating_matched,
    uniqExactIf(u32m, top >= 0.9 * ratings) AS distinct_ml32m_users
FROM totals
LEFT JOIN best USING (u1m);

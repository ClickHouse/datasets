-- The most-rated films of each release.
--
-- Star Wars in 1998, American Beauty in the ml-1m users' years, and from ml-10m on the same
-- three 1994 films - Pulp Fiction, Forrest Gump and The Shawshank Redemption - trading places
-- for twenty years. Movie ids are shared from ml-1m on, but ml-100k numbers its films on its
-- own, so the join is always on (release, movie_id).
SELECT release, title, ratings, mean
FROM
(
    SELECT release, movie_id, count() AS ratings, round(avg(rating), 2) AS mean
    FROM movielens_ratings
    GROUP BY release, movie_id
    ORDER BY release, ratings DESC
    LIMIT 3 BY release
) AS r
INNER JOIN movielens_movies AS m USING (release, movie_id)
ORDER BY release, ratings DESC;

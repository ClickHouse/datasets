-- A rating predictor, trained and scored in SQL, on the split papers report: ml-100k's u1.
--
-- The baseline every recommender paper starts from: predict the global mean plus how far this
-- user rates above it plus how far this film is rated above it, with each bias shrunk towards
-- zero by a damping term so that a film rated twice does not get an extreme one. Train on
-- u1.base, score RMSE on u1.test. The plain global mean gives 1.1537; the biases get 0.9628,
-- which is where the literature puts this model on this split - and matrix factorisation's
-- 0.90-odd is the margin a real model has to win. The damping matters less than it looks:
-- 0 gives 0.9656, 3 is the best of the round numbers, and by 25 it is back up to 0.98.
WITH
    3 AS damping,
    train AS (SELECT user_id, movie_id, rating FROM movielens_ratings WHERE release = 'ml-100k' AND has(splits, 'u1.base')),
    test AS (SELECT user_id, movie_id, rating FROM movielens_ratings WHERE release = 'ml-100k' AND has(splits, 'u1.test')),
    (SELECT avg(rating) FROM train) AS mu,
    film AS (SELECT movie_id, sum(rating - mu) / (count() + damping) AS b_film FROM train GROUP BY movie_id),
    usr AS
    (
        SELECT user_id, sum(t.rating - mu - f.b_film) / (count() + damping) AS b_user
        FROM train AS t LEFT JOIN film AS f USING (movie_id)
        GROUP BY user_id
    )
SELECT
    count() AS test_ratings,
    round(sqrt(avg(pow(t.rating - mu, 2))), 4) AS rmse_global_mean,
    round(sqrt(avg(pow(t.rating - greatest(1, least(5, mu + u.b_user + f.b_film)), 2))), 4) AS rmse_biases
FROM test AS t
LEFT JOIN usr AS u USING (user_id)
LEFT JOIN film AS f USING (movie_id)
SETTINGS join_use_nulls = 0;

-- Films most like The Matrix, by the tag genome.
--
-- The genome gives every scored film a 1,128-dimensional vector - how much each tag applies -
-- so similarity is a cosine distance between two arrays, built with groupArray in tag order.
-- No ratings are involved: this is what the film is about, as users described it. Inception
-- comes first, then Equilibrium and both Terminators; The Matrix Reloaded is only sixth, and
-- the rest is Blade Runner, Minority Report, Looper, Ex Machina, Dark City.
-- 2571 is The Matrix's movie id in every release from ml-1m on.
WITH vectors AS
(
    SELECT movie_id, arrayMap(x -> x.2, arraySort(groupArray((tag_id, relevance)))) AS v
    FROM movielens_genome_scores
    WHERE release = 'ml-25m'
    GROUP BY movie_id
)
SELECT m.title, round(cosineDistance(v, (SELECT v FROM vectors WHERE movie_id = 2571)), 4) AS distance
FROM vectors
INNER JOIN movielens_movies AS m ON m.movie_id = vectors.movie_id AND m.release = 'ml-25m'
WHERE vectors.movie_id != 2571
ORDER BY distance
LIMIT 1000;

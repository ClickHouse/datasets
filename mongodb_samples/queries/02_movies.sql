-- The best-rated films of the sample movie catalogue, reading straight out of the JSON.
SELECT
    data.title::String AS title,
    data.year::String AS year,
    data.imdb.rating::Float64 AS rating,
    data.imdb.votes::String AS votes,
    arrayStringConcat(data.genres[]::Array(String), ', ') AS genres
FROM mongodb_samples
WHERE collection = 'movies' AND rating > 0 AND toUInt32OrZero(data.imdb.votes::String) > 50000
ORDER BY rating DESC
LIMIT 25;

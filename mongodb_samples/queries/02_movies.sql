-- The best-rated films of the sample movie catalogue, reading straight out of the JSON.
--
-- Numbers arrive wrapped: extended JSON writes 6.2 as {"$numberDouble": "6.2"}, so the value is one
-- level down and is a string. A handful of documents write the same field as a bare string instead -
-- 61 of the 23,539 films have rating "" - which is why the casts are the OrZero kind.
--
-- An array of plain strings is read by casting the path itself; `data.genres[]` is the syntax for an
-- array whose elements are JSON objects, and returns nothing here.
SELECT
    data.title::String AS title,
    toUInt16OrZero(data.year.`$numberInt`::String) AS year,
    toFloat64OrZero(data.imdb.rating.`$numberDouble`::String) AS rating,
    toUInt32OrZero(data.imdb.votes.`$numberInt`::String) AS votes,
    arrayStringConcat(data.genres::Array(String), ', ') AS genres
FROM mongodb_samples
WHERE collection = 'movies' AND rating > 0 AND votes > 50000
ORDER BY rating DESC
LIMIT 25;

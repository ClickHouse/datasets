-- The highest ground on Earth, and why the obvious query does not find it.
--
-- `max_m` is precomputed per square and there are minmax indexes on it, so "where is the land
-- above 8,000 m" touches almost none of the table.
--
-- BUT max_m > 8000 ALONE RETURNS NONSENSE. The composite carries isolated corrupt samples, and
-- one of them is enough to put a square off the coast of Western Australia at the top of the
-- list with 8,845 m. Ordering by max_m without qualification, Everest comes EIGHTH, behind
-- single-pixel spikes in Australia, Mozambique and Indonesia.
--
-- The qualification is `mean_m > 3000`, and it works because of what a mountain is: real high
-- ground is surrounded by high ground, so the square containing Everest averages over 4,000 m
-- across its 360,000 samples. An artifact sits in a square that averages -4,000 m, and no single
-- pixel in 360,000 can move that. The other tell is in the output - every real massif spans
-- several squares, every artifact exactly one.
--
-- What comes back is the Himalaya and the Karakoram, and nothing else on Earth, which is correct.
SELECT
    round(lat) AS lat,
    round(lon) AS lon,
    max(max_m) AS highest_m,
    round(avg(mean_m)) AS surrounding_mean_m,
    count() AS squares
FROM elevation_tiles
WHERE max_m > 8000 AND mean_m > 3000
GROUP BY lat, lon
ORDER BY highest_m DESC
LIMIT 20;

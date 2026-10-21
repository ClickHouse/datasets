-- Which classes a naive spectral classifier would confuse.
--
-- Each class gets a thirteen-dimensional centroid - the mean of its band means - and this
-- measures how far apart those centroids are. The pairs at the top of this list are the ones
-- that look alike to a model with no spatial information: it is texture and shape, not colour,
-- that separates a highway from an industrial estate.
-- avgForEach averages the arrays element by element, which is what a centroid is; avg()
-- inside arrayMap() is not allowed, because the aggregation has to happen at the top level.
WITH centroids AS (
    SELECT label, avgForEach(band_mean) AS c
    FROM eurosat GROUP BY label
)
SELECT a.label AS label_a,
       b.label AS label_b,
       round(sqrt(arraySum(arrayMap((x, y) -> pow(x - y, 2), a.c, b.c)))) AS spectral_distance
FROM centroids AS a
CROSS JOIN centroids AS b
WHERE a.label < b.label
ORDER BY spectral_distance ASC
LIMIT 15;

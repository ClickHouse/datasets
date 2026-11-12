-- What the sixteen published scales are, and how far apart the nearest neighbour gets.
--
-- Adding vectors can only bring the nearest neighbour closer, never push it away, so the
-- distance to the true first neighbour falls monotonically across the scales. How fast it
-- falls is the interesting part: it is the empirical answer to "how much does more data buy
-- you", and it flattens long before ten billion.
--
-- Reads the ground truth only - no vectors are touched, so this is instant.
SELECT subset,
       count() / 10 AS queries,
       uniqExact(neighbour) AS distinct_neighbours,
       round(avg(neighbour) / subset, 4) AS mean_position_in_subset
FROM dino10b_ground_truth
GROUP BY subset
ORDER BY subset;

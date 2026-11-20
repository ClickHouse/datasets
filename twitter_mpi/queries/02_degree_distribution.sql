-- The shape of the graph: how many accounts have how many followers, by power of two. A social
-- graph's degree distribution is roughly scale-free, so the counts fall away in a straight line
-- on a log-log plot and the bar below is that line.
SELECT bucket,
       '2^' || toString(bucket) || '–' AS followers_at_least,
       count() AS accounts,
       bar(log2(count()), 0, 26, 50) AS distribution
FROM (
    SELECT intDiv(toUInt32(log2(count())), 1) AS bucket
    FROM twitter_mpi_edges
    GROUP BY target
)
GROUP BY bucket
ORDER BY bucket;

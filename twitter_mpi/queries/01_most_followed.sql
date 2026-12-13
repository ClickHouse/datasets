-- The most-followed accounts: in-degree. The maximum is 3,503,656, which KONECT reports for the
-- same graph, so this doubles as a check that the edge direction did not get reversed on load.
--
-- `target` is the second column of the sort key, not the first, so this reads the target column
-- across the whole table - about 8 GB. The reverse question (who does this account follow) is
-- the cheap one here.
SELECT target AS account, count() AS followers
FROM twitter_mpi_edges
GROUP BY target
ORDER BY followers DESC
LIMIT 1000;

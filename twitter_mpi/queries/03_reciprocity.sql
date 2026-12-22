-- How often following is mutual. KONECT puts reciprocity at 0.3557 for this graph: about a third
-- of follows are returned, which is the finding the dataset exists to demonstrate - an account's
-- follower count says little about whether anyone is listening back.
--
-- Joining two billion edges to themselves would answer it exactly and take a very large machine.
-- This groups the two directions of each pair of accounts instead, and takes one pair in 64 by a
-- hash that is the same for both directions, so a pair is either in the sample whole or not at all.
-- That is enough for three digits.
SELECT countIf(directions = 2) * 2 AS mutual_follows,
       sum(directions) AS follows,
       round(mutual_follows / follows, 4) AS reciprocity
FROM
(
    SELECT uniqExact(source < target) AS directions
    FROM twitter_mpi_edges
    WHERE source != target
      AND cityHash64(least(source, target), greatest(source, target)) % 64 = 0
    GROUP BY least(source, target), greatest(source, target)
);

-- How often following is mutual. KONECT puts reciprocity at 0.3557 for this graph: about a third
-- of follows are returned, which is the finding the dataset exists to demonstrate - an account's
-- follower count says little about whether anyone is listening back.
--
-- Self-joining two billion edges is the expensive query in this directory. The join key is the
-- sort key on one side, which is what makes it survivable at all.
SELECT count() AS mutual_pairs,
       (SELECT count() FROM twitter_mpi_edges) AS total_edges,
       round(mutual_pairs / total_edges, 4) AS reciprocity
FROM twitter_mpi_edges AS a
INNER JOIN twitter_mpi_edges AS b ON a.source = b.target AND a.target = b.source
SETTINGS join_algorithm = 'partial_merge', max_bytes_before_external_sort = '20Gi';

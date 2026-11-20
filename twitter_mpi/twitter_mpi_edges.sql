-- The follower graph: 1,963,263,821 directed edges over 52,579,682 vertices.
--
-- An edge source -> target means source follows target. The graph is directed and is not
-- symmetric: the whole point of the dataset it came from was that follower counts and influence
-- do not line up, so reciprocity is low.
--
-- Vertex identifiers are LDBC's renumbering, 1 to 52,579,682, not Twitter account ids. Nothing
-- here maps back to an account, and no names, handles or tweet text exist in the dataset.
--
-- Sorted by (source, target): the adjacency list of a vertex is one primary key range, which is
-- what every traversal wants. Queries that walk edges backwards - who follows this account - read
-- the target column across the table instead; build a reversed copy if that is the common case.
ATTACH TABLE datasets.twitter_mpi_edges UUID 'b4d8a306-4c2b-5a10-97b3-a3e4ab2a4069'
(
    source UInt32 COMMENT 'the follower',
    target UInt32 COMMENT 'the followed'
)
ENGINE = MergeTree
ORDER BY (source, target)
SETTINGS disk = 'datasets', refresh_parts_interval = 86400;

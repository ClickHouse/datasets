-- The vertex list: 52,579,682 identifiers, 1 to 52,579,682 with no gaps.
--
-- Kept because Graphalytics ships it and because a graph's isolated vertices exist only here -
-- an account that follows nobody and is followed by nobody appears in no edge. Counting those is
-- the one question the edge table cannot answer on its own.
ATTACH TABLE datasets.twitter_mpi_vertices UUID '686bda24-4d6c-5064-90d1-5760fa2e317e'
(
    id UInt32
)
ENGINE = MergeTree
ORDER BY id
SETTINGS disk = 'datasets', refresh_parts_interval = 86400;

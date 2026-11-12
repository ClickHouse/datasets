-- McKay's own census: how many graphs there are on n vertices with e edges, for n up to 30.
--
-- The authority this dataset is checked against, and interesting on its own because it goes
-- so far past what can be enumerated. There are
-- 334,494,316,309,257,669,249,439,569,928,080,028,956,631,479,935,393,064,329,967,834,887,217,734,534,880,582,749,030,521,599,504,384
-- graphs on thirty vertices - ninety-nine digits, which is why these columns are strings and
-- not integers. Nothing shorter works: n = 16 already needs more than 64 bits, n = 24 more
-- than 128, and n = 28 more than 256.
--
--     SELECT n, all_graphs FROM datasets.small_graph_counts WHERE edges IS NULL ORDER BY n
--
-- A row with `edges IS NULL` is the total for that n. The rest break it down by edge count,
-- which is where the shape of the distribution shows: graphs cluster hard around half the
-- possible edges, because that is where the labelled count peaks and the symmetry is lowest.
ATTACH TABLE datasets.small_graph_counts UUID '7d05ee82-9642-5e07-b438-d4d97e7e0da3'
(
    n UInt8,
    edges Nullable(UInt16),         -- NULL on the total row for each n
    connected String,               -- decimal integers, up to 102 digits
    all_graphs String
)
ENGINE = ReplacingMergeTree
-- NULL in a sort key needs saying so explicitly. It is worth it here: the total row for each n
-- genuinely has no edge count, and -1 or 999 as a sentinel would turn every query into a
-- reminder to filter it out.
ORDER BY (n, edges)
SETTINGS allow_nullable_key = 1, disk = 'datasets', refresh_parts_interval = 43200;

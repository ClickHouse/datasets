-- The load ledger, one row per (hierarchy, newsgroup) loaded.
--
-- A UNIT IS A HIERARCHY, and a row here means that hierarchy is completely loaded. The
-- newsgroup cannot be the unit however convenient that would be: the spool interleaves a parent
-- group with its children, so no group can be declared finished before the tar ends. An earlier
-- loader made the group the unit anyway, inserting and recording each one as it went, and the
-- cost was exactly what that implies - interrupt it between the insert and the ledger row and
-- the restart loads those articles again. It happened: dumm-net.boxwerbung held each of its
-- four articles twice.
--
-- So rows now go to a per-hierarchy staging table and are moved into textusenet_articles in one
-- step, with every row of this table written in the same step. Nothing is ever published that
-- this table does not describe, and there is no partial hierarchy to resume into.
--
-- `articles` IS WHAT THE PARSER COUNTED AND `rows_loaded` IS WHAT THE DATABASE HOLDS - counted
-- by grouping the staged rows on the spool path, not by copying the parser's number across.
-- Two columns filled from one counter would agree forever and check nothing.
ATTACH TABLE datasets.textusenet_groups UUID '7ce86e4e-16a3-5d46-aef5-874468d3f411'
(
    hierarchy LowCardinality(String),
    newsgroup LowCardinality(String),           -- as derived from the spool path
    articles UInt64,
    rows_loaded UInt64,
    undated UInt64,
    bytes UInt64,                               -- uncompressed article bytes seen
    loaded_at DateTime
)
ENGINE = ReplacingMergeTree(loaded_at)
-- No PARTITION BY. Hundreds of thousands of rows at most.
ORDER BY (hierarchy, newsgroup)
SETTINGS disk = 'datasets', refresh_parts_interval = 43200;

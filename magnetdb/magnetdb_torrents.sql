-- MagnetDB 2024 (Seidenberger, Pursell and Maiti, University of Oklahoma; CC BY 4.0): 28,606,694
-- torrents whose metadata a magnetico crawler fetched from the BitTorrent DHT between December 2018
-- and October 2024. The info hash is not here: the public release withholds it (see README).
ATTACH TABLE datasets.magnetdb_torrents UUID 'f31da629-5e34-5b1e-bac3-1ac6d67d2a78'
(
    id UInt32 COMMENT 'magnetdb_files.torrent_id',
    name String COMMENT 'the torrent''s name, as its creator set it',
    total_size UInt64 COMMENT 'bytes, the sum of its files',
    discovered_on DateTime('UTC') COMMENT 'when the crawler first fetched its metadata'
)
ENGINE = MergeTree
ORDER BY id
SETTINGS disk = 'datasets', refresh_parts_interval = 43200;

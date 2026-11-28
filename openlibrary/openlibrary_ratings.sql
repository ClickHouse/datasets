-- Star ratings given by Open Library's users, one to five, since May 2018. Anonymous: the dump
-- carries the book and the day, not the person.
ATTACH TABLE datasets.openlibrary_ratings UUID 'a8879a91-35f5-5a91-8c0e-743306950129'
(
    work String COMMENT '/works/OL...W',
    edition Nullable(String) COMMENT 'The edition the reader rated, when they picked one',
    rating UInt8 COMMENT '1 to 5',
    date Date
)
ENGINE = MergeTree
ORDER BY (work, date)
SETTINGS disk = 'datasets', refresh_parts_interval = 86400;

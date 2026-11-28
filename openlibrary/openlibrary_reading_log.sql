-- Open Library's reading log: a book put on a shelf - Want to Read, Currently Reading, Already
-- Read, Stopped Reading - by one of its users, on a day, since October 2017. Anonymous, like the
-- ratings. A book moved from one shelf to another appears on the shelf it is on now.
ATTACH TABLE datasets.openlibrary_reading_log UUID '3931993b-9d83-5beb-8329-d713ca7c125f'
(
    work String COMMENT '/works/OL...W',
    edition Nullable(String) COMMENT 'The edition, when the reader picked one',
    shelf LowCardinality(String) COMMENT 'Want to Read, Currently Reading, Already Read, Stopped Reading',
    date Date
)
ENGINE = MergeTree
ORDER BY (work, date)
SETTINGS disk = 'datasets', refresh_parts_interval = 86400;

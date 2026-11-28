-- Anime that VNDB links visual novels to, with their AniDB, ANN and MyAnimeList ids. From the
-- AniDB API, so CC BY-NC-SA 4.0 rather than ODbL - see the README.
--
-- From VNDB's nightly database export, replaced whole on every load. The columns and types are
-- derived from the export's own schema by vndb/convert.py; see vndb/README.md.
ATTACH TABLE datasets.vndb_anime UUID '326164af-ec76-5772-bce1-15427132ddd3'
(
    `id` Int32,
    `ann_id` Array(Int32),
    `type` LowCardinality(Nullable(String)),
    `year` Nullable(Int16),
    `title_romaji` Nullable(String),
    `title_kanji` Nullable(String),
    `mal_id` Array(Int32)
)
ENGINE = MergeTree
ORDER BY (id)
SETTINGS disk = 'datasets', refresh_parts_interval = 3600;

-- Identifiers on other sites taken from Wikidata, per Wikidata item. CC0.
--
-- From VNDB's nightly database export, replaced whole on every load. The columns and types are
-- derived from the export's own schema by vndb/convert.py; see vndb/README.md.
ATTACH TABLE datasets.vndb_wikidata UUID 'f5d99fbe-9954-5ba8-8379-8d0203e4be85'
(
    `id` Int32,
    `enwiki` Nullable(String),
    `jawiki` Nullable(String),
    `website` Array(String),
    `vndb` Array(String),
    `mobygames` Array(String),
    `mobygames_company` Array(String),
    `gamefaqs_game` Array(Int32),
    `gamefaqs_company` Array(Int32),
    `anidb_anime` Array(Int32),
    `anidb_person` Array(Int32),
    `ann_anime` Array(Int32),
    `ann_manga` Array(Int32),
    `musicbrainz_artist` Array(UUID),
    `twitter` Array(String),
    `vgmdb_product` Array(Int32),
    `vgmdb_artist` Array(Int32),
    `discogs_artist` Array(Int32),
    `acdb_char` Array(Int32),
    `acdb_source` Array(Int32),
    `indiedb_game` Array(String),
    `howlongtobeat` Array(Int32),
    `crunchyroll` Array(String),
    `igdb_game` Array(String),
    `giantbomb` Array(String),
    `pcgamingwiki` Array(String),
    `steam` Array(Int32),
    `gog` Array(String),
    `pixiv_user` Array(Int32),
    `doujinshi_author` Array(Int32),
    `soundcloud` Array(String),
    `humblestore` Array(String),
    `itchio` Array(String),
    `playstation_jp` Array(String),
    `playstation_na` Array(String),
    `playstation_eu` Array(String),
    `lutris` Array(String),
    `wine` Array(Int32),
    `mobygames_game` Array(Int32)
)
ENGINE = MergeTree
ORDER BY (id)
SETTINGS disk = 'datasets', refresh_parts_interval = 3600;

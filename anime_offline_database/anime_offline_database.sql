-- Every anime known to any of ten anime sites, merged into one entry per title: MyAnimeList,
-- AniList, AniDB, Kitsu, Anime-Planet, anisearch, ANN, LiveChart, Simkl and AnimeCountdown.
-- From manami-project's anime-offline-database, ODbL 1.0 + DbCL 1.0; see LICENSE.
--
-- Its main use is as a cross-reference: the *_ids arrays are the entry's ids on the four sites
-- people join on most, pulled out of `sources`, which has every page URL. Arrays rather than single
-- ids because a few dozen entries list two pages on one site.
ATTACH TABLE datasets.anime_offline_database UUID '8abaa1bd-33be-55d9-b782-fbed5301abec'
(
    title String,
    type LowCardinality(String) COMMENT 'TV, MOVIE, OVA, ONA, SPECIAL or UNKNOWN',
    episodes UInt32,
    status LowCardinality(String) COMMENT 'FINISHED, ONGOING, UPCOMING or UNKNOWN',
    season LowCardinality(String) COMMENT 'WINTER, SPRING, SUMMER, FALL, or UNDEFINED',
    year Nullable(UInt16),
    duration_seconds Nullable(UInt32) COMMENT 'Per episode',
    score_arithmetic_geometric_mean Nullable(Float64) COMMENT 'The scores of the sources, normalised to 1-10 and combined; NULL when no source has one',
    score_arithmetic_mean Nullable(Float64),
    score_median Nullable(Float64),
    synonyms Array(String),
    studios Array(String),
    producers Array(String),
    tags Array(String),
    myanimelist_ids Array(UInt32),
    anilist_ids Array(UInt32),
    anidb_ids Array(UInt32),
    kitsu_ids Array(UInt32),
    sources Array(String) COMMENT 'The URL of this anime on every site that has it',
    related_anime Array(String) COMMENT 'URLs of related entries (sequels, side stories...) on the source sites',
    picture String,
    thumbnail String,
    release LowCardinality(String) COMMENT 'The GitHub release this row came from, e.g. 2026-27 (year-week)',
    last_update Date COMMENT 'The release''s lastUpdate'
)
ENGINE = MergeTree
ORDER BY (type, title)
SETTINGS disk = 'datasets', refresh_parts_interval = 21600;

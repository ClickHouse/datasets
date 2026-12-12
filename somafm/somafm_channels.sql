-- The 37 SomaFM channels as https://api.somafm.com/channels.json described them when inktrap's
-- collector ran (August-September 2023): name, genre, DJ, stream playlists, station-ID prerolls.
-- From somafm-json's meta.json (MIT; see LICENSE). One row per channel; joins to
-- somafm_plays.channel on id.
--
-- A snapshot, like the plays: channels added since 2023 (dz2, groovesalad2, ...) are not here,
-- and `listeners` and `last_playing` are one moment's values, not an average.
ATTACH TABLE datasets.somafm_channels UUID '5b93cec7-5ce4-5ab1-b5ac-3c337493cdd0'
(
    id LowCardinality(String) COMMENT 'channel id, e.g. groovesalad',
    title String,
    description String,
    dj String,
    djmail String COMMENT 'the curator''s published somafm.com address',
    genre LowCardinality(String) COMMENT 'one or more genres separated by |, e.g. ambient|electronic',
    image String,
    largeimage String,
    xlimage String,
    twitter String,
    updated DateTime('UTC') COMMENT 'when SomaFM last changed the channel''s logo or description',
    playlists Array(Tuple(url String, format LowCardinality(String), quality LowCardinality(String))) COMMENT '.pls stream playlists',
    preroll Array(String) COMMENT 'station-ID clips played on connect',
    listeners UInt32 COMMENT 'listeners at the moment of collection',
    last_playing String COMMENT '"artist - title" at the moment of collection',
    featured Nullable(UInt32) COMMENT 'SomaFM''s featured-channel rank, set on 8 channels'
)
ENGINE = MergeTree
ORDER BY id
SETTINGS disk = 'datasets', refresh_parts_interval = 86400;

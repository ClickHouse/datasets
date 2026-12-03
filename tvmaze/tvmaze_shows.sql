-- TV shows: one row per show in TVmaze, scripted series, reality, news, sports, talk shows,
-- animation and web series, from every country TVmaze covers.
--
-- Rebuilt whole from tvmaze_show_json FINAL on every run. A show airs either on a broadcast
-- network or on a web channel (a streaming service), so exactly one of network_id and
-- web_channel_id is normally set; both are null for a show TVmaze has not placed anywhere. The
-- networks themselves are in tvmaze_networks.
--
-- summary is TVmaze's HTML as published (<p>, <b>, <i>); see tvmaze/README.md for a plain-text
-- expression.
ATTACH TABLE datasets.tvmaze_shows UUID '607375a3-99df-55f3-a66a-b4c17b0458fb'
(
    id UInt32 COMMENT 'TVmaze show id',
    url String COMMENT 'The show''s page on tvmaze.com - the attribution link TVmaze''s license asks for',
    name String,
    type LowCardinality(String) COMMENT 'Scripted, Reality, Animation, Documentary, Talk Show, News, Sports, Game Show, Variety, Award Show, Panel Show',
    language LowCardinality(String) COMMENT 'Empty when not known',
    genres Array(LowCardinality(String)),
    status LowCardinality(String) COMMENT 'Running, Ended, To Be Determined, In Development',
    runtime Nullable(UInt16) COMMENT 'Minutes per episode when it is fixed; null when episodes vary',
    average_runtime Nullable(UInt16) COMMENT 'Minutes: the mean over the episodes',
    premiered Nullable(Date32) COMMENT 'First episode''s air date',
    ended Nullable(Date32) COMMENT 'Last episode''s air date, for a show that has ended',
    official_site String,
    schedule_time String COMMENT 'HH:MM local time of the network, empty when it has no regular slot',
    schedule_days Array(LowCardinality(String)),
    rating Nullable(Float32) COMMENT 'TVmaze users'' average rating, 1 to 10',
    weight UInt8 COMMENT 'TVmaze''s popularity and completeness score, 0 to 100, used to rank search results',
    network_id Nullable(UInt32) COMMENT 'Broadcast network, see tvmaze_networks',
    web_channel_id Nullable(UInt32) COMMENT 'Streaming service, see tvmaze_networks',
    country_code LowCardinality(String) COMMENT 'ISO 3166-1 alpha-2 of the network or web channel; empty for a global web channel',
    dvd_country_code LowCardinality(String) COMMENT 'Set for a show released straight to DVD',
    imdb String COMMENT 'IMDb title id (tt...)',
    thetvdb Nullable(UInt32),
    tvrage Nullable(UInt32),
    image_medium String COMMENT 'Poster URL on TVmaze''s CDN',
    image_original String,
    summary String COMMENT 'HTML',
    episode_count UInt32 COMMENT 'Episodes in tvmaze_episodes, specials included',
    updated DateTime('UTC') COMMENT 'When anything about the show last changed on TVmaze'
)
ENGINE = MergeTree
ORDER BY id
SETTINGS disk = 'datasets', refresh_parts_interval = 3600;

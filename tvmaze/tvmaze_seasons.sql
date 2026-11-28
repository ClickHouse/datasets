-- Seasons of every show, with where and when each aired. A show can move between networks from
-- one season to the next, which is why the season carries its own network.
ATTACH TABLE datasets.tvmaze_seasons UUID '1e96ef16-cf82-5805-a337-d20c6fb708ea'
(
    show_id UInt32,
    id UInt32 COMMENT 'TVmaze season id: https://www.tvmaze.com/seasons/<id>',
    number UInt32 COMMENT 'As the show counts them; some use years',
    name String COMMENT 'Usually empty; set for named seasons',
    episode_order Nullable(UInt32) COMMENT 'Episodes ordered for the season, when announced',
    premiere_date Nullable(Date32),
    end_date Nullable(Date32),
    network_id Nullable(UInt32) COMMENT 'See tvmaze_networks',
    web_channel_id Nullable(UInt32) COMMENT 'See tvmaze_networks',
    image_original String,
    summary String COMMENT 'HTML'
)
ENGINE = MergeTree
ORDER BY (show_id, number, id)
SETTINGS disk = 'datasets', refresh_parts_interval = 3600;

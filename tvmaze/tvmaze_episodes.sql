-- Episodes of every TVmaze show, specials included: one row per episode.
--
-- From GET /shows/<id>/episodes?specials=1 rather than the episode embed, because the embed leaves
-- specials out and they are a large share of some shows (101 of Doctor Who's 254). A special has
-- a season but no number; `type` tells them apart: regular, significant_special (part of the
-- story) and insignificant_special (a making-of, a recap, a cast reunion).
--
-- Future episodes are here too, as far ahead as TVmaze's schedule goes. Rebuilt whole from
-- tvmaze_show_json FINAL on every run, so an episode TVmaze deletes is gone the next day.
-- Guest cast and guest crew are per-episode requests in the API and are not loaded.
ATTACH TABLE datasets.tvmaze_episodes UUID '90acc400-d70d-5369-96d5-d55f92ed153d'
(
    show_id UInt32,
    id UInt32 COMMENT 'TVmaze episode id: https://www.tvmaze.com/episodes/<id>',
    position UInt32 COMMENT 'Index in the show''s airing order, from 1',
    url String,
    name String,
    season UInt32 COMMENT 'Season number as the show counts them; some use years (2019)',
    number Nullable(UInt32) COMMENT 'Episode number in the season; null for specials',
    type LowCardinality(String) COMMENT 'regular, significant_special or insignificant_special',
    airdate Nullable(Date32) COMMENT 'Local air date on the show''s network',
    airtime String COMMENT 'HH:MM local time; empty when not known',
    airstamp Nullable(DateTime64(0, 'UTC')) COMMENT 'The same moment in UTC',
    runtime Nullable(UInt16) COMMENT 'Minutes',
    rating Nullable(Float32) COMMENT 'TVmaze users'' average rating, 1 to 10',
    image_medium String,
    image_original String,
    summary String COMMENT 'HTML'
)
ENGINE = MergeTree
ORDER BY (show_id, position)
SETTINGS disk = 'datasets', refresh_parts_interval = 3600;

-- GDELT events: every event the project's coders have extracted from world news, 1979 to today.
--
-- One row is one event - an actor doing something to another actor, somewhere, on a day - coded
-- against CAMEO, with a Goldstein conflict/cooperation score and the average tone of the coverage.
-- The same real-world happening appears many times as it is reported; `num_mentions` counts that,
-- and gdelt_mentions has one row per individual article.
--
-- Both generations in one table. GDELT 1.0 ran daily from 1979 and 2.0 every fifteen minutes from
-- February 2015; the schemas differ by exactly the three *_adm2_code geo fields, which are empty
-- for 1.0 rows, and by date_added, which is a day in 1.0 and a timestamp in 2.0. `version` tells
-- them apart and leads the sort key.
ATTACH TABLE datasets.gdelt_events UUID '07ff3a7e-c466-5a5e-95f9-7c8a99c1e6a6'
(
    version LowCardinality(String),           -- '1.0' or '2.0'
    global_event_id UInt64,
    day Date,                                 -- the day the event happened
    month_year UInt32,
    year UInt16,
    fraction_date Float32,                    -- the day as a fraction of the year
    actor1_code LowCardinality(String),
    actor1_name String,
    actor1_country_code LowCardinality(String),
    actor1_known_group_code LowCardinality(String),
    actor1_ethnic_code LowCardinality(String),
    actor1_religion1_code LowCardinality(String),
    actor1_religion2_code LowCardinality(String),
    actor1_type1_code LowCardinality(String),
    actor1_type2_code LowCardinality(String),
    actor1_type3_code LowCardinality(String),

    actor2_code LowCardinality(String),
    actor2_name String,
    actor2_country_code LowCardinality(String),
    actor2_known_group_code LowCardinality(String),
    actor2_ethnic_code LowCardinality(String),
    actor2_religion1_code LowCardinality(String),
    actor2_religion2_code LowCardinality(String),
    actor2_type1_code LowCardinality(String),
    actor2_type2_code LowCardinality(String),
    actor2_type3_code LowCardinality(String),
    is_root_event Bool,
    event_code LowCardinality(String),        -- CAMEO; see queries/ for how to read it
    event_base_code LowCardinality(String),
    event_root_code LowCardinality(String),
    -- 1 verbal cooperation, 2 material cooperation, 3 verbal conflict, 4 material conflict
    quad_class UInt8,
    -- -10 (most conflictual) to +10 (most cooperative), by CAMEO code alone - a property of the
    -- verb, not of this particular event's severity.
    goldstein_scale Nullable(Float32),
    num_mentions UInt32,
    num_sources UInt32,
    num_articles UInt32,
    avg_tone Nullable(Float32),               -- average tone of the covering articles, -100..+100
    actor1_geo_type UInt8,
    actor1_geo_fullname String,
    actor1_geo_country_code LowCardinality(String),
    actor1_geo_adm1_code LowCardinality(String),
    actor1_geo_adm2_code LowCardinality(String),
    actor1_geo_lat Float32,
    actor1_geo_long Float32,
    actor1_geo_feature_id String,
    actor2_geo_type UInt8,
    actor2_geo_fullname String,
    actor2_geo_country_code LowCardinality(String),
    actor2_geo_adm1_code LowCardinality(String),
    actor2_geo_adm2_code LowCardinality(String),
    actor2_geo_lat Float32,
    actor2_geo_long Float32,
    actor2_geo_feature_id String,
    action_geo_type UInt8,
    action_geo_fullname String,
    action_geo_country_code LowCardinality(String),
    action_geo_adm1_code LowCardinality(String),
    action_geo_adm2_code LowCardinality(String),
    action_geo_lat Float32,
    action_geo_long Float32,
    action_geo_feature_id String,
    date_added DateTime,                      -- when GDELT published it; day-precision for 1.0
    source_url String,
    retrieved_at DateTime DEFAULT now()
)
ENGINE = ReplacingMergeTree(retrieved_at)
-- Events are asked about by time and then by place or actor, so day leads. global_event_id makes
-- the key unique: it is GDELT's own identifier and is unique within a generation.
ORDER BY (version, day, global_event_id)
SETTINGS disk = 'datasets', refresh_parts_interval = 300;

-- Downloads per gem, version, day and the Ruby version the client reported (user_agent.ruby, the
-- full version such as 3.3.0; '' when it reported none). ClickGems calls this column ruby_minor.
--
-- Built here from clickgems_downloads, unit by unit as the raw rows arrive, so it always agrees
-- with clickgems_downloads exactly. A SummingMergeTree: rows with the same key may not have been
-- merged yet, so read it with sum(count).
ATTACH TABLE datasets.clickgems_downloads_per_day_by_version_by_ruby UUID '8523a0fa-7812-5d4d-8c15-bda7212b7e60'
(
    date Date,
    gem String,
    version String,
    ruby LowCardinality(String),
    count Int64
)
ENGINE = SummingMergeTree
ORDER BY (gem, version, date, ruby)
SETTINGS disk = 'datasets', refresh_parts_interval = 86400;

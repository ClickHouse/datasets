-- Every edit to every station since 2026-01-14, from /json/stations/changed: one row per version
-- of a station, each a copy of the editable fields as they stood after that edit.
--
-- Radio Browser keeps no edit history older than its current database, which was populated from
-- 2026-01-14 22:54 through 2026-01-15: the 87,318 rows stamped on those two days (as served on
-- 2026-11-28) are that import, not edits, and the real history starts after it: 1,318 versions in
-- the rest of January, 7,066 in November, about half of them new stations. A row from then on is
-- someone submitting or correcting a station through the API.
--
-- The source also forgets: a station that is deleted from the directory takes its versions with
-- it (on 2026-11-28 the endpoint covered exactly the 53,999 stations that still existed). This
-- table keeps every version it has seen, so it becomes the more complete record of the two.
--
--     -- What a station looked like, version by version.
--     SELECT lastchangetime, name, url, tags, countrycode
--     FROM datasets.radio_browser_changes FINAL
--     WHERE stationuuid = '960a81e1-0601-11e8-ae97-52543be04c81' ORDER BY lastchangetime
--
-- `votes` is the station's vote count at the moment of the edit, which is not an edit; for the vote
-- history use radio_browser_stations.
ATTACH TABLE datasets.radio_browser_changes UUID '27987263-6083-51ec-9eef-05257f0ea2a4'
(
    stationuuid UUID,
    lastchangetime DateTime('UTC'),             -- when this version was written
    changeuuid UUID,                            -- the id of this version
    name String,
    url String,
    homepage String,
    favicon String,
    tags Array(String),
    country LowCardinality(String),
    countrycode LowCardinality(String),
    iso_3166_2 LowCardinality(String),
    state String,
    language Array(String),
    languagecodes Array(String),
    votes UInt32,
    geo_lat Nullable(Float64),
    geo_long Nullable(Float64)
)
-- Replacing on the whole key, of which changeuuid is the unique part: each run asks for the edits
-- after the last one it recorded, and when that one cannot be found the API starts again from the
-- beginning, so overlap is normal and collapses here. Count with FINAL.
ENGINE = ReplacingMergeTree
ORDER BY (stationuuid, lastchangetime, changeuuid)
SETTINGS disk = 'datasets', refresh_parts_interval = 1800;

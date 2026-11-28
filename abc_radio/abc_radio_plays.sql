-- Every song the Australian Broadcasting Corporation's music stations have logged as played since
-- 27 April 2014: triple j, triple j Unearthed, Double J, ABC Jazz, ABC Country, ABC Classic,
-- Classic 2, ABC Kids listen and the Hottest 100 station. About eleven million plays.
--
-- One row is one play: *this recording went out on this station at this second*, with the
-- recording's credited artists and the release ABC filed it under. It is the station's own play
-- log, as published at https://music.abcradio.net.au/api/v1/plays/search.json - the same data the
-- "recently played" lists on the ABC's websites and apps are drawn from.
--
--     -- What triple j played most in 2025.
--     SELECT artist, title, count() FROM datasets.abc_radio_plays FINAL
--     WHERE station = 'triplej' AND played_time >= '2025-01-01' AND played_time < '2026-01-01'
--     GROUP BY ALL ORDER BY 3 DESC LIMIT 20
--
-- ReplacingMergeTree, so that loading a day again is harmless: the loader re-fetches the most
-- recent days on every run, because a day is not finished until it is over and ABC edits its logs
-- for a while after that, and a day interrupted between its insert and its ledger row is simply
-- fetched again. Query with FINAL for exact counts; between a reload and the next merge the
-- duplicates are real rows. The key ends in play_id, ABC's own identifier for the play, so two
-- rows only collapse when they are the same play at the same second on the same station.
--
-- The sort key leads with the station because almost every question here is about one station
-- ("what did triple j play") and the stations are very different in character - a classical
-- station's play is a movement of a symphony, a kids' station's is a two-minute song. Time follows,
-- so a date range within a station is a contiguous read.
--
-- Times are UTC as the API gives them. The stations are on Australian eastern time, ten or eleven
-- hours ahead, so a radio "day" in Sydney runs from 13:00 or 14:00 UTC of the day before; convert
-- with toTimeZone(played_time, 'Australia/Sydney') when the local hour matters.
--
-- The text is as ABC logged it. The 2014 rows carry some mojibake - a typographic quote stored
-- as "â" - and classical credits sometimes have a composer with an empty name. Nothing is cleaned.
ATTACH TABLE datasets.abc_radio_plays UUID '22475916-a92e-55e9-88a0-a693364bfa50'
(
    play_id String COMMENT 'ABC''s identifier for the play (the API''s `arid`, e.g. mpL4lemp6L)',
    played_time DateTime('UTC') COMMENT 'when the play started, UTC, to the second',
    station LowCardinality(String) COMMENT 'the service_id: triplej, unearthed, doublej, jazz, country, classic, classic2, kidslisten, h100; see abc_radio_stations',
    recording_id String COMMENT 'ABC''s identifier for the recording; the same song played twice has the same one',
    title String COMMENT 'recording title; for classical, the work and movement',
    artist String COMMENT 'the artist line ABC displays for the play (for classical, usually the composer)',
    duration Nullable(UInt32) COMMENT 'recording length in seconds, NULL when ABC has none (about 1%)',
    version String COMMENT 'the recording''s `metadata` field, a version note such as ''Forever Mix''; empty for nearly all',
    artist_ids Array(String) COMMENT 'every credited artist of the recording, in ABC''s order',
    artist_names Array(String) COMMENT 'parallel to artist_ids',
    artist_types Array(LowCardinality(String)) COMMENT 'parallel: primary, featured, primaryComposer, performer, conductor, arranger, ...',
    artist_roles Array(String) COMMENT 'parallel: the instrument or voice of a performer (violin, soprano), empty otherwise',
    artist_is_australian Array(Nullable(Bool)) COMMENT 'parallel: ABC''s own flag, NULL where ABC has not said - which is about half of all credits',
    release_id String COMMENT 'the release ABC attached to this play; empty when none (about one play in six)',
    release_title String,
    release_format LowCardinality(String) COMMENT 'free text as entered: Album, Single, EP, Soundtrack, ''Deluxe Edition'', ...; mostly empty',
    release_year Nullable(UInt16) COMMENT 'NULL for about two releases in five',
    record_label String,
    catalogue_number String COMMENT 'the release''s `release_album_id`, a label catalogue number where present',
    release_ids Array(String) COMMENT 'every release the recording appears on, of which release_id is the one used for this play',
    countdown LowCardinality(String) COMMENT 'the triple j / Double J countdown the recording placed in (e.g. ''2023'', ''All Time ‘90''), empty otherwise',
    countdown_position Nullable(UInt16) COMMENT 'its position in that countdown'
)
ENGINE = ReplacingMergeTree
ORDER BY (station, played_time, play_id)
SETTINGS disk = 'datasets', refresh_parts_interval = 3600;

-- Every play on KEXP 90.3 FM Seattle since the night of 31 December 2000: each song a DJ put on
-- air, and each "airbreak" - the gap where the DJ talked, read an underwriting spot or a station ID.
--
-- One row is one play as the station logged it, read from https://api.kexp.org/v2/plays/. The
-- music identifiers are MusicBrainz ids, so the `musicbrainz` dataset in this collection joins
-- straight on: `recording_id` to musicbrainz_recording.gid, `release_id` to musicbrainz_release.gid,
-- `release_group_id` to musicbrainz_release_group.gid, `artist_ids` to musicbrainz_artist.gid,
-- `label_ids` to musicbrainz_label.gid. The station only started attaching them in the late 2010s;
-- before that a play has the artist, song and album as the DJ typed them and the ids are mostly
-- empty (measured on 2026-11-28 samples: no recording id in 2005, 2008 or 2015; about three
-- quarters of trackplays in 2020 and 2026).
--
-- Read it with FINAL.
--
-- Plays are edited after they air - a DJ fixes a misspelt artist, attaches the release, writes the
-- note a day later - and occasionally removed. The table is a ReplacingMergeTree keyed on the
-- play's id: reloading a month inserts every play of that month again with a newer `fetched_at`,
-- and a play the API no longer has (checked one by one against /v2/plays/<id>/, which must answer
-- 404) gets a row of its own with `is_deleted` = 1. FINAL keeps the newest version of each play
-- and drops the deleted ones; without it a recently reloaded month is counted twice until the
-- background merges catch up, and deleted plays are still there. At three million rows FINAL costs
-- nothing worth avoiding.
--
-- Ordered by id, not by airdate. The id is the one thing about a play that never changes, and a
-- ReplacingMergeTree collapses rows on its whole sort key: with the airdate in the key, a play
-- whose time was corrected would be two plays forever. Ids are not chronological - id 1 aired in
-- 2017 - so a time range reads more than it would on a time-ordered table; on a table this size
-- that is a few tens of megabytes, and the minmax index on airdate skips most of it anyway, since
-- ids were handed out in large chronological runs.
--
-- What is not here: the API's `uri` and `show_uri` (the play's and the show's id, as URLs).
ATTACH TABLE datasets.kexp_plays UUID 'c28bc30a-6cd9-5284-8500-51caf0c514ce'
(
    id UInt32 COMMENT 'KEXP''s play id; stable, unique, not chronological',
    -- Stored with the station's own time zone, so toDate(airdate) and toHour(airdate) are the
    -- broadcast day and hour in Seattle. The instant is exact whatever zone a query converts it to;
    -- the API gives an offset with every value. Microseconds, because since about 2019 the
    -- automation logs them and two plays can share a second.
    airdate DateTime64(6, 'America/Los_Angeles') COMMENT 'when the play aired',
    show_id UInt32 COMMENT 'kexp_shows.id: the show (one DJ shift) it aired in',
    -- trackplay - a song; airbreak - the DJ talking, a station ID, underwriting. Airbreaks carry
    -- only id, airdate, show, comment and the image columns.
    play_type LowCardinality(String),
    artist String COMMENT 'as credited on air; '''' for an airbreak',
    song String,
    album String,
    -- MusicBrainz ids. Empty or NULL when the station did not attach one, which is every play
    -- before about 2016.
    artist_ids Array(UUID) COMMENT 'musicbrainz_artist.gid of each credited artist',
    recording_id Nullable(UUID) COMMENT 'musicbrainz_recording.gid',
    track_id Nullable(UUID) COMMENT 'musicbrainz_track.gid: the recording on a particular release',
    release_id Nullable(UUID) COMMENT 'musicbrainz_release.gid',
    release_group_id Nullable(UUID) COMMENT 'musicbrainz_release_group.gid',
    labels Array(String) COMMENT 'label names as KEXP has them',
    label_ids Array(UUID) COMMENT 'musicbrainz_label.gid, parallel to labels where both are set',
    -- Date32, because a 1932 reissue's original date is a real value here and DateTime-era types
    -- would turn it into 1970.
    release_date Nullable(Date32),
    -- KEXP's music-department rotation at the time of the play: Heavy, Medium, Light, R/N (recent
    -- and new), Library; '' when not in rotation or not recorded.
    rotation_status LowCardinality(String),
    is_local Bool COMMENT 'a Seattle/Northwest artist, as KEXP flags it',
    is_request Bool COMMENT 'a listener request',
    is_live Bool COMMENT 'a live performance, usually an in-studio session',
    -- The DJ's note on the play: context on the artist, a tour date, a link to the session. Free
    -- text, often several paragraphs; empty on most plays before the 2010s.
    comment String,
    image_uri String COMMENT 'cover art, usually the Cover Art Archive on archive.org',
    thumbnail_uri String,
    location UInt16 COMMENT 'KEXP''s broadcast location id; 1 = Default',
    location_name LowCardinality(String),
    fetched_at DateTime64(3, 'UTC') COMMENT 'when this version was read from the API; the ReplacingMergeTree version',
    is_deleted UInt8 COMMENT '1 on the row that records the API no longer having this play; FINAL drops it',
    INDEX airdate_minmax airdate TYPE minmax GRANULARITY 1
)
ENGINE = ReplacingMergeTree(fetched_at, is_deleted)
ORDER BY id
SETTINGS disk = 'datasets', refresh_parts_interval = 3600;

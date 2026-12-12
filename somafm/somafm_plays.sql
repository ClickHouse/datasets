-- Songs played on the 37 SomaFM channels that existed between 25 August and 3 September 2023:
-- 101,299 plays in nine days, from inktrap's somafm-json (MIT; see LICENSE).
--
-- SomaFM publishes only the last twenty or so plays of each channel, and keeps no archive. This is
-- what one listener's collector gathered, every half hour or so, from about 04:00 PDT on 26 August
-- (the `live` channel's list reaches back to the 25th) until 2023-09-04; there is nothing earlier
-- and nothing later. Inside the window, every channel is missing about eleven hours from 2023-08-31
-- 23:59 PDT, when the collector was down. The other silences over half an hour - 45 of them, none
-- over 80 minutes - are on Drone Zone, Mission Control and n5MD, whose pieces are long.
--
-- One row per play. (channel, played_at) is unique.
--
-- What is not here: the collector's per-channel row number, which numbers rows in the order its
-- runs wrote them and says nothing the timestamp does not.
ATTACH TABLE datasets.somafm_plays UUID '9c50b340-9ead-5e38-b02d-2feeaeaf19db'
(
    channel LowCardinality(String) COMMENT 'SomaFM channel id, e.g. groovesalad; somafm_channels.id',
    -- SomaFM's own time zone: the source gives every value with a -07:00 offset (PDT), and storing
    -- it in San Francisco time makes toHour(played_at) the station's hour. The instant is exact.
    played_at DateTime('America/Los_Angeles') COMMENT 'when the song started',
    artist String,
    title String,
    album String COMMENT 'as the station has it: '''' on 8,126 plays, and (single) / [Single] in several spellings',
    -- SomaFM's "buy" links: usually its own multibuy.cgi redirect to Amazon with the artist,
    -- title and album in the query string; on label channels (n5md, synphaera, ...) the label's or
    -- artist's own page.
    artist_link String,
    album_link String COMMENT ''''' where the source has none: every play on 7soul'
)
ENGINE = MergeTree
ORDER BY (channel, played_at)
SETTINGS disk = 'datasets', refresh_parts_interval = 86400;

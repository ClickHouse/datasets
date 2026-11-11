-- One board's CSV, converted to TSV by asagi2tsv and typed here.
--
-- Everything is read as Nullable(String) and cast explicitly, because the dump writes `\N` for
-- NULL in columns that are integers (`media_w`), booleans (`deleted`) and text alike, and
-- letting ClickHouse infer would make half the schema Nullable and the other half wrong.
--
-- `timestamp_expired` is 0 while a thread is still on the board rather than NULL, so the 0 is
-- turned into NULL here - a post that expired at the epoch is not a thing.
--
-- **Asagi does not store a Unix timestamp.** It stores the America/New_York wall clock as if
-- it were one, and it follows daylight saving. Two independent proofs:
--
--   * 187 /pol/ posts of 1 January 2017 matched by post number against `fourchan_pol`, which
--     carries 4chan's own API timestamp, are out by exactly 18000 seconds - five hours, EST -
--     on every single one.
--   * the hour 02:00-02:59 is **entirely absent** from the stored values on every US
--     spring-forward date - 2015-03-08, 2016-03-13, 2017-03-12, 2018-03-11, 2019-03-10,
--     2021-03-14 - while 00, 01, 03, 04 and 05 are all present. That is the DST gap.
--
-- So the value is reinterpreted: take it as a naive local time and subtract New York's offset
-- at that instant, which is -18000 in winter and -14400 in summer. Treating it as UTC would
-- put every post in this dataset four or five hours into the future and would break any join
-- to anything else.
SELECT
    '__BOARD__'                                        AS board,
    toUInt64OrZero(thread_num)                         AS thread_num,
    toUInt64OrZero(num)                                AS num,
    toUInt32OrZero(subnum)                             AS subnum,
    op = '1'                                           AS op,
    toDateTime(toUInt64OrZero(timestamp), 'UTC')
        - toIntervalSecond(timeZoneOffset(toTimeZone(
              toDateTime(toUInt64OrZero(timestamp), 'UTC'), 'America/New_York'))) AS time,
    if(toUInt64OrZero(timestamp_expired) = 0, NULL,
       toDateTime(toUInt64OrZero(timestamp_expired), 'UTC')
           - toIntervalSecond(timeZoneOffset(toTimeZone(
                 toDateTime(toUInt64OrZero(timestamp_expired), 'UTC'), 'America/New_York')))) AS time_expired,
    ifNull(title, '')                                  AS title,
    ifNull(comment, '')                                AS comment,
    ifNull(name, '')                                   AS name,
    ifNull(trip, '')                                   AS trip,
    ifNull(email, '')                                  AS email,
    ifNull(capcode, '')                                AS capcode,
    ifNull(poster_hash, '')                            AS poster_hash,
    ifNull(poster_country, '')                         AS poster_country,
    deleted = '1'                                      AS deleted,
    sticky = '1'                                       AS sticky,
    locked = '1'                                       AS locked,
    spoiler = '1'                                      AS spoiler,
    ifNull(media_filename, '')                         AS media_filename,
    ifNull(media_orig, '')                             AS media_orig,
    ifNull(media_hash, '')                             AS media_hash,
    toUInt32OrZero(media_size)                         AS media_size,
    toUInt16OrZero(media_w)                            AS media_w,
    toUInt16OrZero(media_h)                            AS media_h,
    ifNull(preview_orig, '')                           AS preview_orig,
    toUInt16OrZero(preview_w)                          AS preview_w,
    toUInt16OrZero(preview_h)                          AS preview_h
FROM file('__FILE__', TSV,
    'num Nullable(String), subnum Nullable(String), thread_num Nullable(String),
     op Nullable(String), timestamp Nullable(String), timestamp_expired Nullable(String),
     preview_orig Nullable(String), preview_w Nullable(String), preview_h Nullable(String),
     media_filename Nullable(String), media_w Nullable(String), media_h Nullable(String),
     media_size Nullable(String), media_hash Nullable(String), media_orig Nullable(String),
     spoiler Nullable(String), deleted Nullable(String), capcode Nullable(String),
     email Nullable(String), name Nullable(String), trip Nullable(String),
     title Nullable(String), comment Nullable(String), sticky Nullable(String),
     locked Nullable(String), poster_hash Nullable(String), poster_country Nullable(String)')

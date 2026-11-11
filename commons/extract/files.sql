-- The MediaWiki `image` table, with the page id joined on and the common EXIF tags broken out.
--
-- `image` is keyed by file name and has no page id of its own, so the join to `page` on
-- (namespace 6, title) is what makes a file row reachable from the categories, the geotags and
-- the structured data - all of which are keyed by page id. The right-hand side is 150 million
-- short rows and builds a hash table of a few gigabytes.
--
-- The output column is `exif`, not `exif_json`, and the alias for the inner `data` object is
-- `exif_data`. The name matters: ch_insert_local pipes Native into `INSERT ... FORMAT Native`
-- and **Native matches columns by name**, so an output column the table does not have is
-- dropped in silence and the table's column gets its default. Called `exif_json`, this
-- loaded 148 million rows with every EXIF blob empty and no error anywhere.
--
-- EXIF arrives as JSON under a `data` key. Rational tags are strings like `12/5` for an
-- f-number and `1/743` for a shutter speed, so each is split on the slash and divided; a tag
-- that is absent, malformed or divides by zero becomes NULL rather than a wrong number.
-- `DateTimeOriginal` is `2015:11:29 16:13:35`, which is not a format any parser accepts until
-- the first two colons are turned into dashes.
WITH JSONExtractRaw(img_metadata, 'data') AS exif_data,
     JSONExtractString(exif_data, 'ExposureTime') AS exposure_raw,
     JSONExtractString(exif_data, 'FNumber') AS fnumber_raw,
     JSONExtractString(exif_data, 'FocalLength') AS focal_raw
SELECT
    ifNull(p.page_id, 0) AS page_id,
    i.img_name AS name,
    i.img_size AS size,
    i.img_width AS width,
    i.img_height AS height,
    toUInt8(i.img_bits) AS bits,
    ifNull(i.img_media_type, '') AS media_type,
    i.img_major_mime AS major_mime,
    i.img_minor_mime AS minor_mime,
    parseDateTimeBestEffortOrZero(i.img_timestamp) AS uploaded,
    i.img_sha1 AS sha1,
    i.img_actor AS uploader,
    JSONExtractString(exif_data, 'Make') AS camera_make,
    JSONExtractString(exif_data, 'Model') AS camera_model,
    parseDateTimeBestEffortOrNull(replaceRegexpOne(
        JSONExtractString(exif_data, 'DateTimeOriginal'),
        '^([0-9]{4}):([0-9]{2}):([0-9]{2})', '\\1-\\2-\\3')) AS taken,
    if(position(exposure_raw, '/') > 0,
       toFloat64OrNull(splitByChar('/', exposure_raw)[1])
           / nullIf(toFloat64OrNull(splitByChar('/', exposure_raw)[2]), 0),
       toFloat64OrNull(exposure_raw)) AS exposure_time,
    toFloat32(if(position(fnumber_raw, '/') > 0,
       toFloat64OrNull(splitByChar('/', fnumber_raw)[1])
           / nullIf(toFloat64OrNull(splitByChar('/', fnumber_raw)[2]), 0),
       toFloat64OrNull(fnumber_raw))) AS f_number,
    toFloat32(if(position(focal_raw, '/') > 0,
       toFloat64OrNull(splitByChar('/', focal_raw)[1])
           / nullIf(toFloat64OrNull(splitByChar('/', focal_raw)[2]), 0),
       toFloat64OrNull(focal_raw))) AS focal_length,
    toUInt32OrNull(JSONExtractString(exif_data, 'ISOSpeedRatings')) AS iso,
    JSONExtractString(exif_data, 'Software') AS software,
    i.img_metadata AS exif
FROM file('__FILE__', MySQLDump) AS i
LEFT JOIN (
    SELECT page_id, page_title FROM file('__FILE2__', MySQLDump) WHERE page_namespace = 6
) AS p ON i.img_name = p.page_title

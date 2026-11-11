-- Every file on Wikimedia Commons: 150 million of them, with dimensions, type, checksum, upload
-- time and the camera that took the photograph.
--
-- This is the MediaWiki `image` table, which is the registry of the current version of every
-- file. It is the one place that says how big the collection actually is: 150,426,045 files,
-- several petabytes of pixels, of which this dataset holds the metadata and none of the bytes.
--
-- **About a sixth of the files carry EXIF, and that is 24 million photographs with the camera
-- make, model and exposure settings.** Those are broken out into columns - `camera_make`,
-- `camera_model`, `taken`, `f_number`, `exposure_time`, `focal_length`, `iso` - and the whole
-- EXIF block is kept as JSON in `exif` for everything else, which runs to a few hundred tags.
-- `taken` is the camera's own clock and is wrong whenever the photographer never set it; a
-- cluster of photographs taken on 1 January 2000 is a factory default, not an event.
--
-- `uploader` is an opaque actor id and not a name. Wikimedia does not publish the `actor`,
-- `user` or `comment` tables, so the id can be counted and grouped but not resolved; the
-- description text each uploader wrote is likewise absent. See the README.
--
-- `name` is the file name in page-title form, with underscores for spaces and no `File:`
-- prefix. `page_id` joins to every other table here.
ATTACH TABLE datasets.commons_files UUID 'fe40f4ca-869a-5338-acd0-315452395a40'
(
    page_id UInt64 COMMENT 'The Commons page of this file; 0 where the image row has no page, which happens for a few thousand stale rows',
    name String COMMENT 'File name with underscores, no File: prefix - Mona_Lisa.jpg',
    size UInt64 COMMENT 'Bytes of the file itself',
    width UInt32 COMMENT 'Pixels; 0 for audio and for formats with no intrinsic size',
    height UInt32,
    bits UInt8 COMMENT 'Bit depth',
    media_type LowCardinality(String) COMMENT 'BITMAP, DRAWING, AUDIO, VIDEO, OFFICE, TEXT, 3D, ...',
    major_mime LowCardinality(String),
    minor_mime LowCardinality(String),
    uploaded DateTime('UTC') COMMENT 'When this version was uploaded',
    sha1 String COMMENT 'Base-36 SHA-1 of the file, as MediaWiki stores it. Equal values are byte-identical files',
    uploader UInt64 COMMENT 'Opaque actor id - stable within a dump, not resolvable to a name',
    camera_make LowCardinality(String) COMMENT 'EXIF Make',
    camera_model String COMMENT 'EXIF Model',
    taken Nullable(DateTime) COMMENT 'EXIF DateTimeOriginal, on the camera clock, in no particular zone',
    exposure_time Nullable(Float64) COMMENT 'Seconds',
    f_number Nullable(Float32),
    focal_length Nullable(Float32) COMMENT 'Millimetres, as recorded - not 35 mm equivalent',
    iso Nullable(UInt32),
    software String COMMENT 'EXIF Software - the camera firmware or the editor that last wrote the file',
    exif String COMMENT 'The whole EXIF block as JSON, empty where there is none'
)
ENGINE = MergeTree
ORDER BY name
SETTINGS disk = 'datasets', refresh_parts_interval = 86400;

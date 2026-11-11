-- How well described Commons is, counted four ways.
--
-- Every number here is a coverage ratio over the same 150 million files, and together they are
-- the honest state of the collection: nearly everything is in a category, because the upload
-- wizard insists; a sixth has EXIF, because that is how many came out of a camera; a third of
-- a per cent has a caption and under a tenth has ever been told what it depicts, because
-- structured data arrived in 2019 and nobody has gone back.
--
-- The `used` row is the one that matters for Commons' own purpose: the share of files that
-- appear on any page of any wiki at all.
SELECT 'files' AS measure, count() AS n, 100.0 AS pct FROM commons_files
UNION ALL
SELECT 'in at least one category', uniqExact(page_id),
       round(100 * uniqExact(page_id) / (SELECT count() FROM commons_files), 2)
FROM commons_categories WHERE type = 'file'
UNION ALL
SELECT 'used on some wiki', uniqExact(file),
       round(100 * uniqExact(file) / (SELECT count() FROM commons_files), 2) FROM commons_usage
UNION ALL
SELECT 'carries EXIF', countIf(camera_make != ''),
       round(100 * countIf(camera_make != '') / count(), 2) FROM commons_files
UNION ALL
SELECT 'geotagged', count(),
       round(100 * count() / (SELECT count() FROM commons_files), 2) FROM commons_geotags
UNION ALL
SELECT 'has a caption', uniqExact(page_id),
       round(100 * uniqExact(page_id) / (SELECT count() FROM commons_files), 2) FROM commons_captions
UNION ALL
SELECT 'says what it depicts', uniqExact(page_id),
       round(100 * uniqExact(page_id) / (SELECT count() FROM commons_files), 2)
FROM commons_statements WHERE property = 'P180';

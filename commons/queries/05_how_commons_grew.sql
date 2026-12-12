-- Twenty years of uploads, by month.
--
-- Commons opened in September 2004. The line is not smooth and the bumps are events: Wiki
-- Loves Monuments every September since 2010, the mass imports from the Bundesarchiv, the
-- Geograph project and a dozen national libraries, and the steady background of phone
-- photographs that now dominates.
--
-- `uploaded` is when the file arrived, not when the photograph was taken - `taken` is the EXIF
-- date and for a scanned archive it can be a century earlier.
SELECT toStartOfMonth(uploaded) AS month,
       count() AS files,
       round(sum(size) / 1e12, 2) AS terabytes,
       countIf(camera_make != '') AS with_exif,
       countIf(major_mime = 'image') AS images,
       uniqExact(uploader) AS uploaders
FROM commons_files
WHERE uploaded >= '2004-09-01' AND uploaded < toStartOfMonth(now())
GROUP BY month
ORDER BY month
FORMAT Chart
SETTINGS chart_y = 'files, images';

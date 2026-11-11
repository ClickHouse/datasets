-- What the 150 million files actually are.
--
-- Overwhelmingly JPEG photographs, and then a long tail that explains what Commons is for:
-- a million SVG diagrams and coats of arms, PDFs of scanned books, Ogg and WAV pronunciation
-- clips for Wiktionary, DjVu scans from archives, STL models, and a surprising quantity of
-- TIFF from museum digitisation programmes.
--
-- `size` sums to several petabytes, which is the collection this dataset is the catalogue of.
SELECT media_type,
       concat(major_mime, '/', minor_mime) AS mime,
       count() AS files,
       formatReadableSize(sum(size)) AS bytes,
       formatReadableSize(round(avg(size))) AS mean_size,
       round(avg(nullIf(width, 0) * nullIf(height, 0)) / 1e6, 1) AS mean_megapixels
FROM commons_files
GROUP BY media_type, mime
ORDER BY files DESC
LIMIT 25;

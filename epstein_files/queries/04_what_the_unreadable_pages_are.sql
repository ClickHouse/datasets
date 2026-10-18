-- The gap in the corpus, made visible rather than hidden. These are the Bates numbers whose
-- scans produced nothing - photographs, handwriting, poor reproductions - and they are exactly
-- the pages a text search can never reach.
--
-- Run this before concluding that something is not in the files.
SELECT count() AS unreadable_pages,
       uniqExact(bates_number) AS unreadable_documents,
       round(100.0 * count() / (SELECT count() FROM epstein_files), 2) AS pct_of_corpus,
       min(bates_number) AS first_bates,
       max(bates_number) AS last_bates
FROM epstein_files
WHERE text = '' OR ocr_confidence = 0;

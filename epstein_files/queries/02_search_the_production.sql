-- Full-text search across the readable pages, with the Bates number so any hit can be looked
-- up in the released PDF.
--
-- `ocr_confidence > 0.9` is not optional: without it the result mixes clean text with OCR
-- noise, and a false positive in a corpus like this is worse than a miss.
SELECT bates_number,
       page,
       round(ocr_confidence, 3) AS conf,
       replaceRegexpAll(substring(text, 1, 180), '\\s+', ' ') AS excerpt
FROM epstein_files
WHERE ocr_confidence > 0.9
  AND text ILIKE '%flight log%'
ORDER BY bates_number, page
LIMIT 20;

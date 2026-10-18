-- The substantial documents in the production, by page count.
SELECT bates_number,
       any(page_count) AS pages,
       round(any(ocr_confidence), 3) AS conf,
       sum(length(text)) AS chars,
       countIf(text = '') AS blank
FROM epstein_files
GROUP BY bates_number
ORDER BY pages DESC, chars DESC
LIMIT 25;

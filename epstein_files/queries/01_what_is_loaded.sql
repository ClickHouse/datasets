-- The corpus by OCR quality. The first column is the one to filter on: a page from a
-- zero-confidence document is a page the engine could not read, not a page that says nothing.
SELECT multiIf(ocr_confidence = 0,    'unreadable (no text)',
               ocr_confidence < 0.5,  'poor',
               ocr_confidence < 0.9,  'mixed',
                                      'clean') AS quality,
       count() AS pages,
       uniqExact(bates_number) AS documents,
       countIf(text = '') AS blank_pages,
       round(avg(length(text))) AS avg_chars
FROM epstein_files
GROUP BY quality
ORDER BY pages DESC;

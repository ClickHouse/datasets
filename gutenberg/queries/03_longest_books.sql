-- The longest works in the collection, by the size of the text itself rather than the file - the
-- Gutenberg header and licence footer are excluded using the offsets the loader recorded.
SELECT
    title, authors[1] AS author, language,
    formatReadableSize(if(footer_start > header_end, footer_start - header_end, length(text))) AS work_size,
    downloads
FROM gutenberg_books
WHERE text != '' AND type = 'Text'
ORDER BY if(footer_start > header_end, footer_start - header_end, length(text)) DESC
LIMIT 25;

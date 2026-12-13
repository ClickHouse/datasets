-- The longest works in the collection, by the size of the text itself rather than the file -
-- the Gutenberg header and license footer are excluded using the offsets the loader recorded.
--
-- The length is cast to UInt64 on both branches of the `if`. Subtracting two UInt32s gives an
-- Int64, because in general it can go negative, and `length()` gives a UInt64; ClickHouse
-- reconciles the two branches as Variant(Int64, UInt64), and a Variant cannot be an ORDER BY
-- key. The condition already guarantees the subtraction is positive.
WITH if(footer_start > header_end,
        toUInt64(footer_start - header_end),
        length(text)) AS work_bytes
SELECT
    title,
    authors[1] AS author,
    language,
    formatReadableSize(work_bytes) AS work_size,
    downloads
FROM gutenberg_books FINAL
WHERE text != '' AND type = 'Text'
ORDER BY work_bytes DESC
LIMIT 1000;

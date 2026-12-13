-- Pages that mention a phrase, through the text index. hasAllTokens narrows to pages with both words, case-insensitively; position() then checks they are adjacent.
-- There is no ORDER BY on purpose: the read stops at the 1000th match, while sorting all of them by date would read the date of every matching granule (tens of thousands, scattered).
SELECT domain, url, date
FROM fineweb
WHERE hasAllTokens(text, 'columnar database') AND position(lower(text), 'columnar database') > 0
LIMIT 1000;

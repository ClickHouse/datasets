-- Pages that mention a phrase, through the text index. hasAllTokens narrows to pages with both words, case-insensitively; position() then checks they are adjacent.
SELECT domain, url, date
FROM fineweb
WHERE hasAllTokens(text, 'columnar database') AND position(lower(text), 'columnar database') > 0
ORDER BY date DESC
LIMIT 20;

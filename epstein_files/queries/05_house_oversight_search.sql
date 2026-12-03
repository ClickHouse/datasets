-- Search the House Oversight release, one row per document. Where the Committee released a text file and an image of the same stamp, the text file wins.
SELECT bates_number,
       source,
       replaceRegexpAll(substring(text, 1, 180), '\\s+', ' ') AS excerpt
FROM epstein_files_house_oversight
WHERE hasAllTokens(text, 'flight manifest')
ORDER BY bates_number, source = 'TEXT' DESC
LIMIT 1 BY bates_number;

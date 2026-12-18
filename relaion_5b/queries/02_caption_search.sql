-- Images whose caption mentions a lighthouse, best-described first. The caption text index finds them without a full scan.
SELECT url, caption, similarity, width, height
FROM relaion_5b
WHERE hasToken(caption, 'lighthouse')
ORDER BY similarity DESC
LIMIT 1000;

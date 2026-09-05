-- Approximate nearest neighbours in embedding space of a given post (uses the HNSW index).
SELECT id, by, substring(text, 1, 120) AS text
FROM hackernews_vectors
ORDER BY cosineDistance(vector, (SELECT vector FROM hackernews_vectors WHERE id = 27742647)) ASC
LIMIT 10;

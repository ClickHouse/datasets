-- Nearest neighbours of the Glacier Express article (uses the HNSW index).
SELECT id, title
FROM dbpedia
ORDER BY cosineDistance(vector, (SELECT vector FROM dbpedia WHERE id = '<dbpedia:Glacier_Express>')) ASC
LIMIT 1000;

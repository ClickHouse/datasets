-- Articles most similar to "The Remains of the Day" (using one of the stored vectors as the query).
SELECT id, title
FROM dbpedia
ORDER BY cosineDistance(vector, (SELECT vector FROM dbpedia WHERE id = '<dbpedia:The_Remains_of_the_Day>')) ASC
LIMIT 1000;

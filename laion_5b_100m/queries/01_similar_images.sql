-- Images similar to image 9999 (a deli restaurant), brute force over 100 M vectors.
SELECT id, url
FROM laion_5b_100m
ORDER BY cosineDistance(vector, (SELECT vector FROM laion_5b_100m WHERE id = 9999)) ASC
LIMIT 1000;

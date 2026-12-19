-- Images similar to a photo of St. Lawrence Bay, Nova Scotia: brute force over 360.8 million image embeddings.
SELECT id, url, caption, cosineDistance(image_embedding, (SELECT image_embedding FROM laion_400m WHERE id = 10000013)) AS distance
FROM laion_400m
ORDER BY distance
LIMIT 1000;

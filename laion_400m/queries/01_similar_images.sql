-- Images similar to a given one (brute force over 400 M image embeddings).
SELECT url, caption FROM laion_400m ORDER BY cosineDistance(image_embedding, (SELECT image_embedding FROM laion_400m WHERE id = 12345)) LIMIT 1000;

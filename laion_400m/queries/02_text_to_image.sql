-- Text-to-image retrieval using a stored text embedding as the query against image embeddings.
SELECT url, caption FROM laion_400m ORDER BY cosineDistance(image_embedding, (SELECT text_embedding FROM laion_400m WHERE caption ILIKE 'a dog and a cat%' LIMIT 1)) LIMIT 1000;

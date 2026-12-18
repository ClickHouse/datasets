-- Text-to-image retrieval: the images closest to the CLIP embedding of the caption "White tulips — Stock Photo".
SELECT id, url, caption, cosineDistance(image_embedding, (SELECT text_embedding FROM laion_400m WHERE id = 10000016)) AS distance
FROM laion_400m
ORDER BY distance
LIMIT 1000;

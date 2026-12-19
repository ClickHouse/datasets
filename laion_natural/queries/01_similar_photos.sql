-- Photographs that look like a given Flickr photo: brute force over 514 million CLIP image embeddings. The vectors are unit length, so the dot product ranks them.
SELECT url, natural_score, dotProduct(embedding, (SELECT embedding FROM laion_natural WHERE domain = 'live.staticflickr.com' AND url = 'https://live.staticflickr.com/861/43217532234_3f26da07aa.jpg' LIMIT 1)) AS similarity
FROM laion_natural
ORDER BY similarity DESC
LIMIT 1000;

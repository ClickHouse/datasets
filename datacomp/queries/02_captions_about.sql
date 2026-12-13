-- The best-matching image-caption pairs for a word. The text index finds the captions; the CLIP ViT-L/14 score ranks how well caption and image agree.
SELECT url, text, clip_l14_similarity_score
FROM datacomp
WHERE hasToken(text, 'lighthouse')
ORDER BY clip_l14_similarity_score DESC
LIMIT 1000;

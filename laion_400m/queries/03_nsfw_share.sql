-- Share of images by CLIP's NSFW label, with the average image-caption similarity of each.
SELECT NSFW, count() AS images, round(count() / sum(count()) OVER (), 4) AS share, round(avg(similarity), 3) AS avg_similarity
FROM laion_400m
GROUP BY NSFW
ORDER BY images DESC;

-- Share of images by NSFW classification and the average image-text similarity.
SELECT NSFW, count() AS images, round(avg(similarity), 3) AS avg_similarity FROM laion_400m GROUP BY NSFW ORDER BY images DESC;

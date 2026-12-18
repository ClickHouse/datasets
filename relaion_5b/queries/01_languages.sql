-- Captions by language: how much of the web's alt text is in each, and how well it describes the image.
SELECT subset, language, count() AS images, round(avg(similarity), 3) AS clip_similarity,
       round(countIf(status = 'success') / count(), 3) AS downloaded
FROM relaion_5b
GROUP BY subset, language
ORDER BY images DESC
LIMIT 1000;

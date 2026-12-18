-- The websites with the most images, and how many of those images were still online when LAION downloaded them.
SELECT domain, count() AS images, round(countIf(status = 'success') / count(), 3) AS downloaded,
       round(avg(original_width)) AS avg_width, round(avg(punsafe), 4) AS avg_punsafe
FROM relaion_5b
GROUP BY domain
ORDER BY images DESC
LIMIT 1000;

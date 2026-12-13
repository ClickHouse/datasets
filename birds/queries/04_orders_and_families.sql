-- The taxonomic shape of the data: orders and the families inside them.
SELECT `order`, uniqExact(family) AS families, uniqExact(species) AS species, count() AS observations
FROM birds
WHERE `order` != ''
GROUP BY `order`
ORDER BY observations DESC
LIMIT 1000;

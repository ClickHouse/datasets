-- Where in the cell human proteins live: genes by main subcellular location, and how many of them
-- are in more than one place at once - about half the proteome.
SELECT
    location,
    count() AS genes,
    countIf(length(main_location) + length(additional_location) > 1) AS multi_localising
FROM datasets.hpa_subcellular
ARRAY JOIN main_location AS location
GROUP BY location
ORDER BY genes DESC;

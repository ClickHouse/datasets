-- The same bird in every language the GBIF backbone knows a name for.
SELECT language, groupArray(name) AS names
FROM birds_vernacular_names
WHERE taxonkey = (SELECT any(taxonkey) FROM birds WHERE vernacularname = 'Barn Swallow')
GROUP BY language
ORDER BY language
LIMIT 1000;

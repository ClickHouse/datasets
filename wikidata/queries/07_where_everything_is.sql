-- Every coordinate in Wikidata, rounded to a degree, as a density map of what has been
-- catalogued rather than of what exists.
--
-- `P625` is the coordinate location, and there are around ten million of them. What the map
-- shows is editor attention: Germany, France and the Netherlands are solid because their
-- heritage registers were imported wholesale, and large parts of the world are empty not
-- because nothing is there but because nobody has typed it in.
--
-- `globe` is worth checking before plotting. Q2 is Earth; Wikidata also holds coordinates on
-- Mars, the Moon, Titan and a few hundred other bodies, and they would otherwise land in the
-- Atlantic.
SELECT round(longitude) AS lon,
       round(latitude) AS lat,
       count() AS places
FROM wikidata_claims
WHERE property = 'P625' AND snaktype = 'value' AND globe = 'Q2'
  AND latitude IS NOT NULL AND longitude IS NOT NULL
GROUP BY lon, lat
ORDER BY places DESC
LIMIT 1000;

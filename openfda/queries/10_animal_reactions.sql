-- What is reported after veterinary drugs, by species.
SELECT animal.species AS species, r.veddra_term_name AS reaction, count() AS reports, countIf(serious_ae) AS serious
FROM openfda_animal_events
ARRAY JOIN reaction AS r
GROUP BY species, reaction
ORDER BY reports DESC
LIMIT 1000;

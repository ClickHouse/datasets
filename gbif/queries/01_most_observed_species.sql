-- The most recorded species.
SELECT species, kingdom, count() * 10 AS records_estimate FROM gbif_occurrences_sample10 WHERE species != '' GROUP BY species, kingdom ORDER BY records_estimate DESC LIMIT 1000;

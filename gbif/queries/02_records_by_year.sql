-- Records per year: the rise of citizen science.
SELECT year, count() AS records, countIf(basisofrecord = 'HUMAN_OBSERVATION') AS observations, countIf(basisofrecord = 'PRESERVED_SPECIMEN') AS specimens FROM gbif_occurrences WHERE year BETWEEN 1900 AND toYear(today()) GROUP BY year ORDER BY year;

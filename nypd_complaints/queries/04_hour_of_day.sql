-- At what hour do different offenses happen?
SELECT toHour(complaint_begin) AS hour, countIf(offense_description = 'ROBBERY') AS robbery, countIf(offense_description = 'BURGLARY') AS burglary, countIf(offense_description = 'GRAND LARCENY') AS grand_larceny
FROM nypd_complaints WHERE complaint_begin > '2010-01-01' GROUP BY hour ORDER BY hour;

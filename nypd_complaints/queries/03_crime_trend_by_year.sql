-- Felonies, misdemeanors and violations per year.
SELECT toYear(date_reported) AS year, countIf(offense_level = 'FELONY') AS felonies, countIf(offense_level = 'MISDEMEANOR') AS misdemeanors, countIf(offense_level = 'VIOLATION') AS violations
FROM nypd_complaints GROUP BY year ORDER BY year;

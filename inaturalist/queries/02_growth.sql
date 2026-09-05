-- Observations per year and research-grade share.
SELECT toYear(observed_on) AS year, count() AS observations, round(avg(quality_grade = 'research') * 100, 1) AS research_grade_percent FROM inaturalist_observations WHERE year >= 2008 GROUP BY year ORDER BY year;

-- Adverse drug event reports by year: how many, how serious, and who sends them.
SELECT
    toYear(receive_date) AS year,
    count() AS reports,
    round(100 * countIf(serious) / reports, 1) AS serious_percent,
    round(100 * countIf(seriousness_death) / reports, 1) AS death_percent,
    round(100 * countIf(reporter_qualification = 'Consumer or non-health professional') / reports, 1) AS from_consumers_percent,
    round(medianIf(patient_age_years, patient_age_years BETWEEN 0 AND 120)) AS median_age
FROM openfda_drug_events
WHERE receive_date IS NOT NULL
GROUP BY year
ORDER BY year;

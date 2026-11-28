-- New clinicians per year, by kind. Nurse practitioners overtook new physicians around 2021 and
-- have not looked back: the US meets more and more of its demand for primary care with NPs and
-- physician assistants, whose numbers grew every year of the 2010s.
--
-- Grouped by the first characters of the primary taxonomy code: 207/208 allopathic and
-- osteopathic physicians, 363L nurse practitioners, 363A physician assistants, 1835 pharmacists,
-- 163W registered nurses, 101Y counselors, 1041 social workers, 3902 students in training.
--
-- Read the recent physician numbers with the last column beside them. A taxonomy is what the
-- provider says now, and a doctor's NPI is now usually issued in medical school or residency
-- under 390200000X (student), switching to a specialty years later - so the cohorts of 2023-2026
-- count most of their future physicians as students for the time being.
SELECT
    toYear(enumeration_date) AS year,
    countIf(substring(primary_taxonomy, 1, 3) IN ('207', '208')) AS physicians,
    countIf(startsWith(primary_taxonomy, '363L')) AS nurse_practitioners,
    countIf(startsWith(primary_taxonomy, '363A')) AS physician_assistants,
    countIf(startsWith(primary_taxonomy, '1835')) AS pharmacists,
    countIf(startsWith(primary_taxonomy, '163W')) AS registered_nurses,
    countIf(startsWith(primary_taxonomy, '101Y') OR startsWith(primary_taxonomy, '1041')) AS counselors_social_workers,
    countIf(startsWith(primary_taxonomy, '3902')) AS students
FROM nppes_providers
WHERE entity_type = 'Individual' AND enumeration_date >= '2008-01-01'
GROUP BY year
ORDER BY year;

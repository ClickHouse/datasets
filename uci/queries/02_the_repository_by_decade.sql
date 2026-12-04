-- What the repository holds, by subject area and the decade each dataset was created.
--
-- The repository began in 1987 as an FTP archive of the datasets machine learning papers were
-- using. The classics - Iris, Wine, Mushroom - are from before it; most of what is in it now was
-- donated in the 2010s and 2020s, and the mix of subjects moved with the field.
SELECT intDiv(year_created, 10) * 10 AS decade,
       count() AS datasets,
       countIf(area = 'Biology') AS biology,
       countIf(area = 'Health and Medicine') AS health,
       countIf(area = 'Computer Science') AS computer_science,
       countIf(area = 'Business') AS business,
       countIf(area = 'Physics and Chemistry') AS physics_chemistry,
       countIf(area = 'Social Science') AS social_science,
       countIf(area = 'Engineering') AS engineering,
       countIf(area NOT IN ('Biology', 'Health and Medicine', 'Computer Science', 'Business',
                            'Physics and Chemistry', 'Social Science', 'Engineering')) AS other
FROM uci_datasets
WHERE year_created IS NOT NULL
GROUP BY decade
ORDER BY decade;

-- What PLATEAU covers: municipalities and buildings by prefecture, and how recent the surveys are.
--
-- A municipality is surveyed in one fiscal year and appears once. Coverage is a few hundred of
-- Japan's ~1,720 municipalities, concentrated in the big metropolitan areas.
SELECT any(p.prefecture) AS prefecture,
       count() AS municipalities,
       sum(d.buildings) AS buildings,
       min(d.fiscal_year) AS oldest_survey,
       max(d.fiscal_year) AS newest_survey
FROM plateau_datasets AS d
LEFT JOIN
(
    SELECT prefecture_code, any(prefecture) AS prefecture
    FROM plateau_buildings GROUP BY prefecture_code
) AS p ON p.prefecture_code = substring(d.city_code, 1, 2)
GROUP BY substring(d.city_code, 1, 2)
ORDER BY buildings DESC;

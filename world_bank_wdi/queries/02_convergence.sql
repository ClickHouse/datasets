-- Do poor countries grow faster than rich ones? The oldest question in growth econometrics,
-- and one WDI is built to answer: initial GDP per capita against subsequent growth. A negative
-- correlation within a region is "conditional convergence".
--
-- Countries only. Without the is_aggregate join the forty-eight regional and income aggregates
-- would enter as extra "economies" that are sums of the rest, and each would land in whichever
-- region bucket its empty region string fell into.
SELECT
    c.region,
    count() AS countries,
    round(corr(log(gdp_1990), growth_pct), 3) AS convergence_corr,
    round(median(growth_pct), 2) AS median_growth_pct
FROM
(
    SELECT country_code,
           anyIf(value, year = 1990) AS gdp_1990,
           anyIf(value, year = 2023) AS gdp_2023,
           (pow(gdp_2023 / gdp_1990, 1.0 / 33) - 1) * 100 AS growth_pct
    FROM world_bank_wdi
    WHERE indicator_code = 'NY.GDP.PCAP.KD' AND year IN (1990, 2023)
    GROUP BY country_code
    HAVING gdp_1990 > 0 AND gdp_2023 > 0
) AS g
INNER JOIN world_bank_wdi_countries AS c USING (country_code)
WHERE NOT c.is_aggregate AND c.region != ''
GROUP BY c.region
HAVING countries >= 5
ORDER BY convergence_corr;

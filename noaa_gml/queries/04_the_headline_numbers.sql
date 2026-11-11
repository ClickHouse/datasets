-- The two numbers at the top of https://gml.noaa.gov/ccgg/trends/global.html - the latest
-- global monthly mean, and the same month a year earlier - and the year before that.
--
-- The label is not called `month`: an alias of that name would shadow the column, and both the
-- window and ORDER BY would then sort the formatted strings.
SELECT label, ppm, change_in_a_year
FROM
(
    SELECT
        month,
        formatDateTime(month, '%M %Y') AS label,
        average AS ppm,
        round(average - lagInFrame(average, 12) OVER (ORDER BY month ROWS BETWEEN 12 PRECEDING AND CURRENT ROW), 2) AS change_in_a_year
    FROM noaa_gml_monthly
    WHERE gas = 'co2' AND site = 'global'
)
ORDER BY month DESC
LIMIT 13;

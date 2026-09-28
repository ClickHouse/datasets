-- How rarely these things trade. Most of the companies quoted in a year are quoted a few dozen
-- times in the whole year - that is what an illiquid market looks like from the data side, and it
-- is why Andy Pavlo was collecting it.
SELECT
    year,
    count() AS companies,
    round(avg(quotes)) AS mean_quotes,
    quantile(0.5)(quotes) AS median_quotes,
    max(quotes) AS busiest,
    countIf(quotes < 100) AS quoted_under_100_times
FROM stocks_intraday_symbols
GROUP BY year
ORDER BY year;

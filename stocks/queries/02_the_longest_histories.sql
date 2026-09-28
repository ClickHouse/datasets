-- The companies this collection followed longest, with the name the source had for them. Anything
-- reaching back to 1970 was already listed when the data begins, so these are floors, not lifespans.
SELECT
    d.symbol,
    any(s.name) AS company,
    min(d.date) AS first_day,
    max(d.date) AS last_day,
    count() AS trading_days,
    round(count() / dateDiff('year', min(d.date), max(d.date) + 1), 0) AS days_per_year
FROM stocks_daily d
LEFT JOIN stocks_symbols s USING (symbol)
GROUP BY d.symbol
HAVING trading_days > 5000
ORDER BY trading_days DESC, d.symbol
LIMIT 25;

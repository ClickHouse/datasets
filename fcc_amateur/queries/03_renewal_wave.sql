-- A US amateur license runs ten years, so renewals arrive in waves that echo the issuing waves a
-- decade earlier. This is the clearest thing in the history table.
SELECT toStartOfMonth(log_date) AS month,
       countIf(code = 'LIISS') AS issued,
       countIf(code = 'LIREN') AS renewed,
       countIf(code = 'LIEXP') AS expired
FROM fcc_amateur_history
WHERE log_date >= '2000-01-01'
GROUP BY month
ORDER BY month
FORMAT Chart;

-- Where the money goes, in the words of the people who spent it.
--
-- `purpose` is written on the form by the filer, so it is not a taxonomy: "MEDIA BUY",
-- "CATERING", "POLLING", "SALARY", and a thousand variations on each. Grouping it raw is the
-- only honest way to see what it says, and what it says is that campaigns are mostly media,
-- payroll and postage.
SELECT upper(purpose) AS purpose,
       count() AS payments,
       round(sum(amount) / 1e6, 1) AS total_millions
FROM fec_operating_expenditures
WHERE cycle >= 2020 AND purpose != '' AND amount > 0
GROUP BY purpose
ORDER BY total_millions DESC
LIMIT 1000;

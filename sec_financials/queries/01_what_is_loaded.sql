-- The archive: filings and facts per year, and how many distinct companies reported.
SELECT toYear(s.filed) AS filed_year,
       uniqExact(s.cik) AS companies,
       count() AS filings,
       sum(q.facts) AS facts
FROM sec_financials_submissions AS s
INNER JOIN (SELECT adsh, count() AS facts FROM sec_financials GROUP BY adsh) AS q USING (adsh)
WHERE s.filed > toDate('1970-01-01')
GROUP BY filed_year
ORDER BY filed_year;

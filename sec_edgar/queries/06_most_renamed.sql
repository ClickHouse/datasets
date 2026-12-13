-- The listed companies that have changed their name most often, with every name in order.
--
-- A CIK is permanent and the name is not: shells become biotech companies, miners become crypto
-- miners become AI companies. former_names in sec_edgar_companies keeps each earlier name with the
-- dates it was used, and sec_edgar_filings.company shows which name each filing was made under.
SELECT
    cik,
    name AS current_name,
    tickers,
    length(former_names) AS renames,
    arrayStringConcat(arrayMap(x -> concat(x.name, ' (', toString(x.from), ')'),
                      arrayReverse(former_names)), ' > ') AS history
FROM sec_edgar_companies
WHERE notEmpty(tickers)
ORDER BY renames DESC
LIMIT 1000;

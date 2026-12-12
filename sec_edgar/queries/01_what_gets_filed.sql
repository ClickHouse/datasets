-- What EDGAR receives, year by year since 1993: the ten form types with the most filings over the
-- whole archive, and how their volume has moved.
--
-- Form 4 (insider transactions) is the single biggest form and only went electronic in 2003; 8-K
-- current reports took off with the 2004 expansion of the items that require one; Form D went
-- electronic in 2009. 1993 and 1994 are the phase-in years, when most filers were still on paper.
WITH top AS
(
    SELECT form FROM sec_edgar_filings GROUP BY form ORDER BY count() DESC LIMIT 10
)
SELECT
    toYear(date_filed) AS year,
    count() AS filings,
    uniqExact(cik) AS filers,
    countIf(form = '4') AS form_4,
    countIf(form = '8-K') AS form_8k,
    countIf(form = '10-K') AS form_10k,
    countIf(form = 'D') AS form_d,
    countIf(form = '13F-HR') AS form_13f,
    countIf(form NOT IN top) AS other
FROM sec_edgar_filings
GROUP BY year
ORDER BY year
FORMAT Chart
SETTINGS chart_y = 'form_4, form_8k, form_10k, form_d, form_13f';

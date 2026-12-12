-- How often listed companies announce that a director or an executive officer is leaving or
-- arriving: 8-K item 5.02, month by month, with the share of all 8-Ks that carry it.
--
-- The item numbers of an 8-K are in sec_edgar_filing_details, not in the quarterly index. Only
-- filers with a ticker today are counted, which leaves out the long tail of funds and shells -
-- and also every company that has since been delisted, so the early years undercount.
SELECT
    toStartOfMonth(d.filing_date) AS month,
    countIf(has(d.items, '5.02')) AS item_5_02,
    count() AS all_8k,
    round(item_5_02 / all_8k, 3) AS share
FROM sec_edgar_filing_details AS d
WHERE d.form = '8-K'
  AND d.filing_date >= '2005-01-01'
  AND d.cik IN (SELECT cik FROM sec_edgar_companies WHERE notEmpty(tickers))
GROUP BY month
ORDER BY month
FORMAT Chart
SETTINGS chart_y = 'item_5_02';

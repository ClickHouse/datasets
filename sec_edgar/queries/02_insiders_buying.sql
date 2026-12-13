-- Companies whose insiders have been buying their own shares on the open market in the newest
-- quarter of the insider data sets: the number of different insiders who bought, and what they
-- paid.
--
-- Open-market purchases (transaction code P) are the rare kind of insider trade - most Form 4
-- lines are grants, option exercises and tax withholding - and several insiders buying at once is
-- the pattern people look for. A Form 4 can name several reporting owners (a fund and its general
-- partner), so the buyers are counted from sec_edgar_insider_owners, and amendments (4/A) are
-- left out so that a corrected filing does not count twice. Funds and directors buying in an IPO
-- or a private placement report those purchases with code P too, which is what puts a
-- just-listed company at the top of some quarters.
WITH (SELECT max(unit) FROM sec_edgar_units WHERE family = 'insider') AS latest
SELECT
    any(s.issuer_name) AS issuer,
    t.issuer_trading_symbol AS ticker,
    uniqExact(o.owner_cik) AS insiders,
    count() AS purchases,
    round(sum(t.trans_shares * t.trans_price_per_share) / 1e6, 2) AS million_usd,
    min(t.trans_date) AS first,
    max(t.trans_date) AS last
FROM sec_edgar_insider_nonderiv_trans AS t
INNER JOIN sec_edgar_insider_submissions AS s USING (accession_number)
INNER JOIN sec_edgar_insider_owners AS o USING (accession_number)
WHERE t.unit = latest AND s.unit = latest AND o.unit = latest
  AND t.trans_code = 'P' AND t.trans_acquired_disposed = 'A'
  AND t.document_type = '4'
GROUP BY t.issuer_cik, ticker
HAVING insiders >= 3
ORDER BY insiders DESC, million_usd DESC
LIMIT 1000;

-- What the Congressional Research Service says a bill does, searched.
--
-- The summaries are the CRS's plain-language account, rewritten each time a bill is amended,
-- and they are far more searchable than bill text because they are written to be read. The
-- text is the HTML the CRS produced, so extractTextFromHTML turns it into prose.
SELECT b.congress AS congress,
       count() AS bills_mentioning,
       countIf(b.became_law) AS of_which_enacted
FROM govinfo_bill_summaries AS s
INNER JOIN govinfo_bills AS b
    ON b.congress = s.congress AND b.bill_type = s.bill_type AND b.number = s.number
WHERE positionCaseInsensitive(s.text, 'artificial intelligence') > 0
GROUP BY congress
ORDER BY congress;

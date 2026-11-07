-- Searching what Congress actually wrote, rather than what was said about it.
--
-- `govinfo_bill_summaries` is the Congressional Research Service's account of a bill;
-- `govinfo_bill_text` is the bill. They disagree more often than you would expect, because a
-- summary is written about the measure as a whole and a provision can be three lines in the
-- middle of a thousand pages.
--
-- What comes out is a decade of legislative attention. "Artificial intelligence" appears in
-- no bill at all in the 113th Congress (2013-14) and in 708 of the 119th. "Climate change"
-- peaks in the 117th at 435 and falls to 254 while the total number of bills keeps rising.
-- Cryptocurrency goes from 4 to 112, semiconductors from 6 to 111.
--
-- Only the introduced versions are counted, so that a bill which passed both chambers is not
-- counted four times over. Note this counts bills *introduced*, which is a measure of what
-- members wanted to be seen proposing; join `govinfo_bills` on `became_law` for the much
-- shorter list of what passed.
SELECT congress,
       countIf(position(lower(text), 'artificial intelligence') > 0) AS artificial_intelligence,
       countIf(position(lower(text), 'climate change') > 0) AS climate_change,
       countIf(position(lower(text), 'cryptocurrency') > 0
               OR position(lower(text), 'digital asset') > 0) AS crypto,
       countIf(position(lower(text), 'semiconductor') > 0) AS semiconductors,
       count() AS measures_introduced
FROM govinfo_bill_text
WHERE version IN ('ih', 'is')
GROUP BY congress
ORDER BY congress;

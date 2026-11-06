-- Most of what the Supreme Court files is not a decision.
--
-- Counting rows for `scotus` gives 115,243 for the 1990s, which is about fifteen hundred
-- times what the Court actually decides. The explanation is in the second column: a cluster
-- is created for every entry in the orders list, and the Court denies certiorari several
-- thousand times a year. Those rows have a U.S. Reports citation, a case name and a date,
-- and are indistinguishable from a decision by any of them.
--
-- What separates them is that nobody ever cites a cert denial. Filtering on citation_count
-- recovers the shape every account of the Court describes: the merits docket grew to the
-- early 1980s and has fallen by three quarters since.
--
-- The last row is a partial decade.
SELECT intDiv(toYear(c.date_filed), 10) * 10 AS decade,
       count() AS clusters,
       countIf(c.citation_count = 0) AS never_cited_by_anyone,
       countIf(c.citation_count >= 10) AS cited_ten_times_or_more,
       round(countIf(c.citation_count >= 10) / 10.0) AS per_year
FROM courtlistener_clusters AS c
INNER JOIN courtlistener_dockets AS d ON d.id = c.docket_id
WHERE d.court_id = 'scotus' AND c.date_filed BETWEEN '1790-01-01' AND today()
GROUP BY decade
ORDER BY decade;

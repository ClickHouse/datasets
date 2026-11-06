-- Who actually writes the case law.
--
-- Not the Supreme Court: it accounts for 4.9% of the cases here, and most of that is its
-- orders list rather than decisions. Nearly two thirds of everything comes from state courts
-- - 36.7% state appellate, 24.3% state supreme - with federal appeals at 18.8% and the
-- federal district courts at 12.5%.
--
-- The `mean_times_cited` column is the one to read down. It tracks the level of the court
-- almost exactly: a federal district opinion is cited 2.5 times on average, a state appellate
-- one 4.1, a state supreme court 11.3, a federal court of appeals 16.3. Precedent is
-- something a court acquires by sitting higher up, and the size of the effect is measurable.
SELECT ct.full_name AS court,
       ct.jurisdiction AS jurisdiction,
       count() AS cases,
       round(avg(c.citation_count), 2) AS mean_times_cited,
       min(c.date_filed) AS earliest
FROM courtlistener_clusters AS c
INNER JOIN courtlistener_dockets AS d ON d.id = c.docket_id
INNER JOIN courtlistener_courts AS ct ON ct.id = d.court_id
WHERE c.date_filed BETWEEN '1600-01-01' AND today()
GROUP BY court, jurisdiction
ORDER BY cases DESC
LIMIT 20;

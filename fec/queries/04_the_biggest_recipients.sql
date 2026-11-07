-- The committees that took the most itemised individual money, and who they are.
--
-- The top of this list is not candidates. It is the party committees and the big conduit
-- organisations - ActBlue and WinRed - which pass contributions through to the campaigns
-- underneath them, so their totals are everybody else's money counted once on its way past.
SELECT c.name AS committee,
       c.committee_type AS type,
       c.party AS party,
       count() AS contributions,
       round(sum(t.amount) / 1e6) AS total_millions
FROM fec_individual_contributions AS t
INNER JOIN fec_committees AS c ON c.cmte_id = t.cmte_id AND c.cycle = t.cycle
WHERE t.cycle = 2024 AND t.amount > 0
GROUP BY committee, type, party
ORDER BY total_millions DESC
LIMIT 20;

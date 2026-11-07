-- Following one candidate's money from the committees that gave it.
--
-- fec_committee_contributions is the PAC and party money: one committee giving to a
-- candidate, with the candidate named. Joining it to the committee table says who those
-- donors were, which is the question the raw file cannot answer on its own.
SELECT cand.name AS candidate,
       cand.office AS office,
       cand.party AS party,
       count() AS contributions_received,
       round(sum(p.amount)) AS total_dollars,
       uniqExact(p.cmte_id) AS distinct_committees
FROM fec_committee_contributions AS p
INNER JOIN fec_candidates AS cand ON cand.cand_id = p.cand_id AND cand.cycle = p.cycle
WHERE p.cycle = 2024 AND p.amount > 0
GROUP BY candidate, office, party
ORDER BY total_dollars DESC
LIMIT 20;

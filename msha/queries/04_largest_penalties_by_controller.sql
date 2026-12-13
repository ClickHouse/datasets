-- Who pays the most in mine safety penalties: assessed civil penalties since 2000, summed by the
-- controlling company of the mine, with how much of it has been paid. Joined to the Mines data
-- set for the controller's name; Assessed Violations carries the violator, which is often an
-- operating subsidiary.
SELECT
    m.current_controller_name AS controller,
    count() AS assessed_violations,
    round(sum(a.proposed_penalty_amt) / 1e6, 2) AS proposed_musd,
    round(sum(a.current_assessment_amt) / 1e6, 2) AS assessed_musd,
    round(sum(a.paid_proposed_penalty_amt) / 1e6, 2) AS paid_musd,
    uniqExact(a.mine_id) AS mines
FROM datasets.msha_assessed_violations AS a
INNER JOIN datasets.msha_mines AS m ON m.mine_id = a.mine_id
GROUP BY controller
ORDER BY assessed_musd DESC
LIMIT 1000

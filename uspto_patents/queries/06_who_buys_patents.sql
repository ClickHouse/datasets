-- Who acquires the most granted US patents from someone else: assignments recorded at the USPTO,
-- leaving out the routine employee-to-employer assignment, security interests, releases and name
-- changes by way of the Office of the Chief Economist's classification of each conveyance. One
-- recorded document can transfer thousands of patents, so this counts patents, not deals.
SELECT ee.ee_name AS acquirer,
       uniqExact(d.grant_doc_num) AS patents_acquired,
       uniqExact(a.rf_id) AS recorded_documents,
       min(a.record_dt) AS first_recorded,
       max(a.record_dt) AS last_recorded
FROM uspto_patents_assignment AS a
INNER JOIN uspto_patents_assignment_conveyance AS c USING (rf_id)
INNER JOIN uspto_patents_assignment_assignee AS ee USING (rf_id)
INNER JOIN uspto_patents_assignment_documentid AS d USING (rf_id)
WHERE c.convey_ty = 'assignment' AND NOT ifNull(c.employer_assign, false)
  AND d.grant_doc_num != ''
GROUP BY acquirer
ORDER BY patents_acquired DESC
LIMIT 1000;

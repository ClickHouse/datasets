-- Following one rulemaking from proposal to final rule.
--
-- The Regulation Identifier Number is the thread. An agency gets a RIN when it opens a
-- rulemaking and keeps it through the proposed rule, the comment period, the final rule and
-- any correction, so grouping on it reconstructs the whole proceeding — including how long
-- it took, which is the number nobody publishes.
--
-- Across the whole Register there are 13,091 RINs that produced both a proposal and a final
-- rule, and the median one took 315 days from first appearance to last. The tail is long:
-- EPA's 2070-AB27, significant new use rules for chemical substances, has 296 documents
-- spread over 9,670 days, because some RINs are not a proceeding so much as a standing
-- programme the agency returns to.
--
-- Change the agency to follow a different one. The arrays are in date order because the
-- aggregation is.
SELECT arrayJoin(rin) AS rin_id,
       any(agency) AS issued_by,
       min(date) AS opened,
       max(date) AS latest,
       dateDiff('day', min(date), max(date)) AS days,
       count() AS documents,
       groupArray(doc_type) AS steps,
       argMin(subject, date) AS subject
FROM govinfo_fr_documents
WHERE length(rin) > 0 AND agency = 'ENVIRONMENTAL PROTECTION AGENCY'
GROUP BY rin_id
HAVING documents > 2 AND has(steps, 'rule') AND has(steps, 'proposed_rule')
ORDER BY days DESC
LIMIT 20;

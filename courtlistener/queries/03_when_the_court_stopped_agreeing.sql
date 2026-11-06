-- The Supreme Court's norm of consensus, and the decade it broke.
--
-- For most of the nineteenth century the Court spoke with one voice: 1.2% of its opinion
-- documents in the 1800s were dissents. The rate climbs through the 1940s to 9.4% and
-- concurrences follow the same curve, which is the end of a convention rather than a change
-- in the law - a Chief Justice who had been the Court's most frequent dissenter took over in
-- 1941 and stopped discouraging separate writing.
--
-- `citation_count > 0` is doing real work here. Without it the denominator fills with cert
-- denials and orders, which outnumber decisions by more than ten to one and are never
-- dissented from. It also makes the last row misleading in the other direction: a case
-- decided in 2024 has had no time to be cited, so most of the 2020s are filtered out.
--
-- `intDiv(toYear(...), 20) * 20` rather than toStartOfInterval: date_filed is a Date32 and
-- reaches back to 1658, while toStartOfInterval returns a plain Date, whose range starts at
-- 1970. Anything earlier comes back wrapped - 1919 becomes 2089 - and sorts into the wrong
-- bucket instead of failing.
SELECT intDiv(toYear(c.date_filed), 20) * 20 AS era,
       uniqExact(c.id) AS cases,
       count() AS opinion_documents,
       round(100 * countIf(o.type LIKE '%dissent%') / count(), 2) AS pct_dissent,
       round(100 * countIf(o.type LIKE '%concur%') / count(), 2) AS pct_concurrence,
       round(100 * countIf(o.per_curiam) / count(), 2) AS pct_per_curiam
FROM courtlistener_opinions AS o
INNER JOIN courtlistener_clusters AS c ON c.id = o.cluster_id
WHERE o.cluster_id IN (
          SELECT cl.id FROM courtlistener_clusters AS cl
          INNER JOIN courtlistener_dockets AS d ON d.id = cl.docket_id
          WHERE d.court_id = 'scotus')
  AND c.citation_count > 0
  AND c.date_filed BETWEEN '1800-01-01' AND today()
GROUP BY era
ORDER BY era;

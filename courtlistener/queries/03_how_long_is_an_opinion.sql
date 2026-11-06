-- Opinions have been getting longer, and dissents were always longer than majorities.
--
-- The text is markup for most of the collection, so it is run through extractTextFromHTML
-- before being measured; counting the raw column would be measuring the amount of XML the
-- Harvard scanning project emitted.
SELECT toStartOfInterval(c.date_filed, INTERVAL 20 YEAR) AS era,
       count() AS opinions,
       round(avg(length(extractTextFromHTML(o.text)))) AS mean_characters,
       round(quantile(0.5)(length(extractTextFromHTML(o.text)))) AS median_characters,
       round(100 * countIf(o.type LIKE '%dissent%') / count(), 2) AS pct_dissents
FROM courtlistener_opinions AS o
INNER JOIN courtlistener_clusters AS c ON c.id = o.cluster_id
WHERE c.date_filed BETWEEN '1800-01-01' AND today() AND o.text != ''
GROUP BY era
ORDER BY era;

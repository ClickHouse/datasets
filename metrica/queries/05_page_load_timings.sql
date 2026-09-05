-- Median page load timings (DOMComplete) by browser (UserAgent id).
SELECT UserAgent, count() AS hits, quantile(0.5)(DOMCompleteTiming) AS median_dom_complete_ms
FROM metrica_hits WHERE DOMCompleteTiming > 0 GROUP BY UserAgent HAVING hits > 10000 ORDER BY hits DESC;

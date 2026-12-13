-- What insurers pay for a standard office visit, by rate file: CPT 99213, an established patient,
-- 20-29 minutes - the most billed code in American medicine.
--
-- Each rate file covers a network or a product in some states; the median is over every provider
-- group's contracted rate in it. Only dollar rates (negotiated type 'negotiated' or 'fee
-- schedule') of the latest edition of each source; a percentage of billed charges is not a price.
WITH latest AS (SELECT source, max(edition) AS edition FROM payer_prices_rate_files GROUP BY source)
SELECT
    f.source,
    f.file_name,
    count() AS prices,
    round(quantile(0.1)(r.negotiated_rate), 2) AS p10,
    round(median(r.negotiated_rate), 2) AS median,
    round(quantile(0.9)(r.negotiated_rate), 2) AS p90
FROM payer_prices_rates AS r
INNER JOIN payer_prices_rate_files AS f USING (file_id)
WHERE (r.file_id, r.item) IN (
        SELECT file_id, item FROM payer_prices_items WHERE billing_code_type = 'CPT' AND billing_code = '99213')
  AND r.negotiated_type IN ('negotiated', 'fee schedule')
  AND r.negotiated_rate BETWEEN 1 AND 10000
  AND (f.source, f.edition) IN (SELECT source, edition FROM latest)
GROUP BY f.source, f.file_name
ORDER BY median DESC
LIMIT 1000;

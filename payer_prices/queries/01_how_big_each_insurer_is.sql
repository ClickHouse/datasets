-- How much each insurer publishes: the latest edition of every source, its plans, its distinct
-- rate files, and their size as served (compressed).
--
-- UnitedHealthcare's in-network files alone are about 97 TB a month. Plans are counted by their
-- (type, id): an employer with several plan options has one EIN and several rows in the index.
WITH latest AS (SELECT source, max(edition) AS edition FROM payer_prices_indexes GROUP BY source)
SELECT
    source,
    edition,
    (SELECT uniqExact(plan_id_type, plan_id) FROM payer_prices_plans p
     WHERE (p.source, p.edition) = (l.source, l.edition)) AS plans,
    (SELECT countIf(file_type = 'in_network') FROM payer_prices_files f
     WHERE (f.source, f.edition) = (l.source, l.edition)) AS in_network_files,
    (SELECT formatReadableSize(sumIf(bytes, file_type = 'in_network')) FROM payer_prices_files f
     WHERE (f.source, f.edition) = (l.source, l.edition)) AS in_network_size
FROM latest AS l
ORDER BY source;

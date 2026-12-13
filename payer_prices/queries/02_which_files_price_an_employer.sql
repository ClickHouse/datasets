-- Which rate files price a given employer's health plans.
--
-- Every employer plan an insurer administers is in its index, by name and EIN. This finds the
-- plans of employers whose name matches, and the in-network files that hold their negotiated
-- rates - the files the next phase of this dataset loads. Change the pattern to any employer.
SELECT
    p.source,
    p.plan_sponsor_name,
    p.plan_name,
    p.plan_id,
    uniqExact(t.file_key) AS in_network_files,
    any(t.file_name) AS example_file
FROM payer_prices_plans AS p
INNER JOIN payer_prices_toc AS t USING (source, edition, index_id, structure)
WHERE (p.plan_sponsor_name ILIKE '%university%' OR p.plan_name ILIKE '%university%')
  AND t.file_type = 'in_network'
  AND p.edition >= today() - 45
GROUP BY ALL
ORDER BY in_network_files DESC
LIMIT 1000;

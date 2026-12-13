-- How often each element appears in a computed material, and the most common partner element for each.
SELECT
    element,
    count() AS entries,
    uniqExact(material_id) AS materials,
    round(avg(n_elements), 2) AS avg_elements_per_material,
    topKArray(3)(arrayFilter(x -> x != element, elements)) AS top_partners
FROM datasets.nomad_entries
ARRAY JOIN elements AS element
GROUP BY element
ORDER BY entries DESC
LIMIT 1000;

-- The intermediaries - law firms, banks, corporate service providers - that set up the most
-- offshore entities. Morning Star Holdings in Nevis (35,358, Paradise Papers), then Mossack
-- Fonseca's own Bahamas office, UBS Trustees and Credit Suisse Trust: the banks are on this list
-- because a bank's trust arm asks the law firm for the company on its client's behalf.
--
-- An intermediary that appears under slightly different names (with and without "LTD.") is
-- counted once per spelling; ICIJ's same_intermediary_as edges link only a few of them.
SELECT
    i.name AS intermediary,
    any(i.countries) AS based_in,
    count() AS entities,
    uniqExact(e.jurisdiction_description) AS jurisdictions,
    topK(3)(e.jurisdiction_description) AS mostly_in,
    any(i.leak) AS leak
FROM icij_offshore_leaks_relationships AS r
JOIN icij_offshore_leaks_nodes AS i ON i.node_id = r.node_id_start AND i.node_type = 'intermediary'
JOIN icij_offshore_leaks_nodes AS e ON e.node_id = r.node_id_end AND e.node_type = 'entity'
WHERE r.rel_type = 'intermediary_of'
GROUP BY intermediary
ORDER BY entities DESC
LIMIT 1000;

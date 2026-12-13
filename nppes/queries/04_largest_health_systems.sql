-- The organisations with the most subparts. A chain registers each pharmacy, dialysis centre,
-- clinic or lab that bills on its own as a subpart with its own NPI, naming the parent's legal
-- business name - so counting subparts by parent shows who operates the most sites, and in how
-- many states. Pharmacy chains and dialysis lead (Walgreens, Fresenius, Costco), followed by
-- the home health companies and the hospital systems.
SELECT
    parent_organization_name,
    count() AS subparts,
    uniqExact(practice_state) AS states,
    topK(3)(practice_state) AS main_states,
    min(enumeration_date) AS first_subpart,
    max(enumeration_date) AS newest_subpart
FROM nppes_providers
WHERE entity_type = 'Organization' AND is_organization_subpart = 'Y' AND parent_organization_name != ''
GROUP BY parent_organization_name
ORDER BY subparts DESC
LIMIT 1000;

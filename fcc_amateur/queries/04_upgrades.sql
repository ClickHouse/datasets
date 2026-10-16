-- Who upgrades, and from what. previous_operator_class is set when the FCC records a class change,
-- so this is the upgrade path as the licence file remembers it.
SELECT previous_operator_class AS from_class, operator_class AS to_class, count() AS n
FROM fcc_amateur_licenses
WHERE previous_operator_class != '' AND operator_class != ''
  AND previous_operator_class != operator_class
GROUP BY from_class, to_class
ORDER BY n DESC
LIMIT 20;

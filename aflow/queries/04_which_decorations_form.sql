-- How much of chemical space would form at all: the share of AFLOW's binary and ternary
-- decorations with a negative formation enthalpy, by the element they contain. A negative formation
-- enthalpy is necessary for a compound to exist, not sufficient - it must also beat every
-- competing phase - so this is an upper bound on what each element can make.
SELECT
    element,
    count() AS decorations,
    round(100 * countIf(enthalpy_formation_atom < 0) / count(), 1) AS pct_negative,
    round(median(enthalpy_formation_atom), 3) AS median_ev_per_atom,
    round(min(enthalpy_formation_atom), 2) AS most_negative
FROM datasets.aflow_entries FINAL
ARRAY JOIN species AS element
WHERE catalog IN ('LIB2', 'LIB3') AND enthalpy_formation_atom IS NOT NULL
GROUP BY element
HAVING decorations >= 1000
ORDER BY pct_negative DESC;

-- Which elements the dataset covers, and how much of it each one is in.
--
-- OMat24 was built to span most of the periodic table, so the tail matters as much as the head: a
-- potential trained on it is only as good for an element as the number of calculations containing it.
SELECT
    element,
    count() AS calculations,
    round(100 * count() / (SELECT count() FROM omat24), 2) AS pct_of_rows,
    round(avg(natoms), 1) AS avg_atoms_in_cell
FROM omat24
ARRAY JOIN elements AS element
GROUP BY element
ORDER BY calculations DESC;

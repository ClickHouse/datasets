-- The terms no integer type can hold: everything that does not fit an Int256, longest first.
-- Fermat numbers, Mersenne numbers, factorials and the other things that run away.
SELECT concat('A', leftPad(toString(o.a_number), 6, '0')) AS id,
       o.n,
       length(o.value_str) AS digits,
       substring(o.value_str, 1, 30) AS starts_with,
       s.name
FROM oeis o
INNER JOIN oeis_sequences s ON s.a_number = o.a_number
WHERE o.value IS NULL
ORDER BY digits DESC
LIMIT 25;

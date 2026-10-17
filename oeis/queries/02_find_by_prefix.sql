-- The thing the OEIS is actually for: you have a few numbers and want to know what they are.
-- 1, 1, 2, 5, 14, 42 - the Catalan numbers, and everything else that starts the same way.
--
-- value_str, not value, because matching a sequence of digits is a string question and must be
-- exact for terms no integer type can hold.
SELECT concat('A', leftPad(toString(t.a_number), 6, '0')) AS id,
       s.name,
       s.terms
FROM (
    SELECT a_number, groupArray(value_str) AS head
    FROM (SELECT a_number, n, value_str FROM oeis ORDER BY a_number, n)
    GROUP BY a_number
) t
INNER JOIN oeis_sequences s ON s.a_number = t.a_number
WHERE arraySlice(t.head, 1, 6) = ['1', '1', '2', '5', '14', '42']
ORDER BY t.a_number
LIMIT 25;

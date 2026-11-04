-- The 'core' sequences: the couple of hundred entries the encyclopedia is built around, with
-- their first six terms. Sloane's own answer to "where should I start".
SELECT concat('A', leftPad(toString(s.a_number), 6, '0')) AS id,
       s.name,
       arrayStringConcat(
           arraySlice(groupArray(o.value_str), 1, 6), ', ') AS first_terms
FROM oeis_sequences s
INNER JOIN oeis_keywords k ON k.a_number = s.a_number AND k.keyword = 'core'
INNER JOIN (SELECT a_number, n, value_str FROM oeis ORDER BY a_number, n) o
        ON o.a_number = s.a_number
GROUP BY s.a_number, s.name
ORDER BY s.a_number
LIMIT 1000;

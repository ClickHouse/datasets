-- How fast do sequences grow? Bucket them by the number of digits their last published term
-- has, which separates the polynomial from the exponential from the merely enormous.
SELECT digits_of_last_term,
       count() AS sequences,
       any(example) AS an_example
FROM (
    SELECT a_number,
           length(argMax(value_str, n)) AS digits_of_last_term,
           concat('A', leftPad(toString(a_number), 6, '0')) AS example
    FROM oeis
    GROUP BY a_number
)
GROUP BY digits_of_last_term
ORDER BY digits_of_last_term
LIMIT 1000;

-- The topological classification, which is what makes these catalogues catalogues.
--
-- Remove the three two-body collision points from the shape sphere and the remaining surface
-- has a free group on two generators as its fundamental group. Every collisionless periodic
-- orbit is then a word in `a`, `A`, `b`, `B` - and two orbits with the same word are the same
-- orbit continuously deformed. A new word is a genuinely new solution.
--
-- The length of the word is a measure of how complicated the orbit is, and it tracks the
-- period: more loops round the collision points takes longer.
SELECT word_length AS letters,
       count() AS orbits,
       round(min(scaled_period), 2) AS min_scaled_period,
       round(max(scaled_period), 2) AS max_scaled_period,
       argMin(orbit, scaled_period) AS simplest,
       any(free_group_word) AS a_word
FROM three_body_orbits
WHERE free_group_word != '' AND scaled_period IS NOT NULL
GROUP BY letters
ORDER BY letters;

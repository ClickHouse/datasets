-- The figure-eight, which is where this whole subject restarted.
--
-- Three equal masses chase each other round a single closed curve shaped like an 8, each a
-- third of a period behind the last. Cris Moore found it numerically in 1993; Chenciner and
-- Montgomery proved it exists in 2000; Galan and others showed it is linearly stable, which
-- for a three-body orbit is rare. It is `I.A-1` here, the first row of the oldest catalogue,
-- and its free group word is `BabA`.
--
-- The three initial positions are collinear and the two outer bodies start with the same
-- velocity - that is the "isosceles collinear" configuration every orbit in this family uses.
SELECT orbit, free_group_word, period, scaled_period,
       round(energy, 6) AS energy,
       vx1, vy1,
       round(return_error, 12) AS closes_to
FROM three_body_orbits
WHERE family = 'equal_mass_planar' AND orbit = 'I.A-1';

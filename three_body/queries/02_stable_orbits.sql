-- The stable ones. There are 15,408 of them out of 148,137.
--
-- "Linearly stable" means the monodromy matrix - what one period does to a small displacement -
-- has no eigenvalue outside the unit circle, so a nudge does not grow exponentially. For the
-- three-body problem this is the difference between a solution that could exist in nature and
-- one that is a curiosity of exact arithmetic. Almost all known periodic orbits are unstable.
SELECT family,
       count() AS orbits,
       countIf(stability = 'S') AS stable,
       round(100 * countIf(stability = 'S') / count(), 2) AS pct
FROM three_body_orbits
WHERE stability != ''
GROUP BY family
ORDER BY orbits DESC;

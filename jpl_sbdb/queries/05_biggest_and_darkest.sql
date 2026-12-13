-- The bodies anyone has actually measured, biggest first, with how much light they reflect. An
-- albedo of 0.04 is charcoal; 0.6 is fresh snow. Most asteroids are much nearer the charcoal.
SELECT full_name, class, diameter AS diameter_km, albedo, rot_per AS rotation_hours, h
FROM jpl_sbdb_bodies
WHERE diameter IS NOT NULL AND albedo IS NOT NULL
ORDER BY diameter DESC LIMIT 1000;

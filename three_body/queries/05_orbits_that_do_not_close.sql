-- Which published initial conditions actually come back.
--
-- Every row here is supposed to be periodic: integrate for exactly T and you should be where
-- you started. `return_error` is how far off that is after one period of integration at a
-- relative tolerance of 1e-12, and for most orbits it is around 1e-10.
--
-- Where it is not, the cause is almost never the arithmetic. These orbits are mostly linearly
-- unstable, so an error in the tenth decimal place of an initial condition is amplified by the
-- Lyapunov factor over one period - and the older catalogues print ten digits. The long-period
-- unequal-mass orbits are the ones that suffer: at T = 130 there is simply more amplifying to
-- do. `energy_drift` is the control; where it stays small, the integrator was fine and the
-- initial condition was short.
SELECT family, orbit, round(period, 3) AS T, stability,
       return_error, energy_drift, integration_steps
FROM three_body_orbits
ORDER BY return_error DESC
LIMIT 1000;

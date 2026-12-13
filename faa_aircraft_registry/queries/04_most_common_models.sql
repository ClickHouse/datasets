-- The most common aircraft on the US register, by exact model, with the median year they were
-- built. The light singles of the 1960s and 70s still dominate - the median Piper Cherokee 140
-- registered today was built in 1968 - with two exceptions: Cirrus, and the delivery drones.
-- Zipline's P2 is a "hybrid lift" aircraft, and each one carries an N-number like any other.
--
-- A model here is the full seven-character code, so a Cessna 172M and a 172N are different rows;
-- group on substring(code, 1, 5) for a coarser cut, except for manufacturer code 061, which the
-- FAA uses as a catch-all for small unmanned aircraft from many makers.
SELECT
    m.manufacturer,
    m.model,
    m.aircraft_type,
    count() AS aircraft,
    toUInt16(median(a.year_manufactured)) AS median_year,
    any(m.seats) AS seats
FROM faa_aircraft AS a
JOIN faa_aircraft_models AS m ON m.code = a.aircraft_model_code
WHERE a.status_code = 'V'
GROUP BY m.manufacturer, m.model, m.aircraft_type
ORDER BY aircraft DESC
LIMIT 1000;

-- Sixty years of spacecraft, by the decade each one's trajectory begins. This is a count of what
-- JPL tracks, not of what flew - it is heavy on planetary missions and light on Earth orbit.
SELECT
    concat(toString(intDiv(toYear(ephem_start), 10) * 10), 's') AS decade,
    count() AS spacecraft,
    groupArray(8)(name) AS examples
FROM jpl_horizons_spacecraft
GROUP BY decade ORDER BY decade;

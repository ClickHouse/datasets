-- The number of active state-based armed conflicts every year since 1946, by type, from the
-- UCDP/PRIO Armed Conflict Dataset - the series behind most charts of "wars in the world".
--
-- Colonial (extrasystemic) wars end with decolonisation in the 1970s; interstate wars are rare
-- throughout; the long rise is intrastate conflict, and since the 2000s more and more of it is
-- internationalised - foreign troops fighting on one side of a civil war.
SELECT
    year,
    countIf(type_of_conflict = 1) AS extrasystemic,
    countIf(type_of_conflict = 2) AS interstate,
    countIf(type_of_conflict = 3) AS intrastate,
    countIf(type_of_conflict = 4) AS internationalised,
    count() AS conflicts,
    countIf(intensity_level = 2) AS wars
FROM ucdp_conflicts
GROUP BY year
ORDER BY year
FORMAT Chart
SETTINGS chart_y = 'extrasystemic, interstate, intrastate, internationalised';

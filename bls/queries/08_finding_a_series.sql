-- How to find anything in ten million series: search the label, then read the codes.
--
-- `label` is `title` where BLS published one and, for the thirty-four surveys that publish none,
-- the names of the codes the identifier is made of. It is the only searchable text in the
-- dataset. `attrs` is then how to go sideways - having found one series, the map says which area,
-- item and adjustment it is, and changing one value finds its neighbours.
SELECT
    series_id,
    label,
    concat(toString(begin_year), '-', toString(end_year)) AS span,
    attrs
FROM bls_series
WHERE survey = 'cu' AND label ILIKE '%gasoline, unleaded regular%'
  AND attrs['area_code'] = '0000'
ORDER BY series_id
LIMIT 20;

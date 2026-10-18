-- Every name for one place, in every language - and the identifiers that are not names.
--
-- This is the trap the alternate names table sets. `isolanguage` is documented as a language
-- code, but GeoNames overloads it: 'wkdt' is a Wikidata id, 'link' is a URL, 'post' a postal
-- code, 'iata'/'icao' airport codes. A search index built from this table without filtering
-- offers 'Q649' and a Wikipedia URL as things the place is called.
SELECT
    multiIf(isolanguage = 'wkdt', 'Wikidata id',
            isolanguage = 'link', 'URL',
            isolanguage = 'post', 'postal code',
            isolanguage IN ('iata', 'icao', 'faac'), 'airport code',
            isolanguage = '',     'unlabelled name',
            'name in ' || isolanguage) AS kind,
    count() AS n,
    any(alternate_name) AS example
FROM geonames_alternate_names
WHERE geonameid = 524901        -- Moscow
GROUP BY kind
ORDER BY n DESC
LIMIT 20;

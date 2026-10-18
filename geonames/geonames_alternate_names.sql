-- What else each place is called - and several things that are not names at all.
--
-- 19.2 million rows: 'Moscow' in sixty languages, historical names, abbreviations, airport
-- codes. This is the table a geocoder searches, and the authoritative version of the truncated
-- `alternate_names` column on geonames.
--
-- ONE IN TEN ROWS IS NOT A NAME. `isolanguage` is documented as a language code and mostly is,
-- but GeoNames overloads it to carry other identifiers in the same column:
--
--   wkdt   1,114,871   a Wikidata id, 'Q649'
--   link     720,718   a URL, usually Wikipedia
--   post               a postal code
--   iata, icao, faac   airport codes
--   abbr               an abbreviation
--   fr_1793            the name under the French Republican administration
--
-- So "every name for this place" is `WHERE isolanguage NOT IN ('wkdt', 'link', 'post')` or
-- better a positive filter on the languages you want. Without it a search index picks up
-- 'Q649' and 'https://en.wikipedia.org/wiki/Moscow' as things the place is called. The empty
-- language - 7.3 million rows, the largest group - means an unlabelled name, which is a name.
--
--     -- Every Wikipedia article about Mount Fuji, and its Wikidata id.
--     SELECT isolanguage, alternate_name FROM datasets.geonames_alternate_names
--     WHERE geonameid = 1848518 AND isolanguage IN ('link', 'wkdt')
ATTACH TABLE datasets.geonames_alternate_names UUID '3d7088d3-3be6-583b-ab24-c6638eb5a951'
(
    alternate_name_id UInt32,
    geonameid UInt32,                           -- joins geonames
    -- A language code, or one of the pseudo-languages above. Empty means an unlabelled name.
    isolanguage LowCardinality(String),
    alternate_name String,
    is_preferred Bool,                          -- the preferred name in that language
    is_short Bool,                              -- a short form: 'California' for 'State of California'
    is_colloquial Bool,                         -- a nickname
    is_historic Bool,                           -- no longer in use; see valid_from/valid_to
    valid_from String,                          -- free text in the source, often empty
    valid_to String
)
ENGINE = MergeTree
-- No PARTITION BY. 19 million rows.
-- By place, because every use of this table starts from a geonameid in geonames.
ORDER BY (geonameid, isolanguage, alternate_name_id)
SETTINGS disk = 'datasets', refresh_parts_interval = 86400;

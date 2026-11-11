-- One BLS mapping file -> rows of bls_codes.
--
-- These are the little lookup tables beside each survey - `cu.area`, `jt.dataelement`,
-- `wp.group` - and their shape is always the same whatever the dimension is called: the code
-- first, what it means second, and between zero and three more columns describing where it sits
-- in the survey's published hierarchy. So the first two are taken by position and the rest keep
-- their own names in `attrs`, which is the only part that needs the header.
--
-- The splitter is substituted in because thirteen of these files, from three surveys last
-- revised in the 1990s, are not tab-separated at all - they are columns of text lined up with
-- spaces. Where such a file still starts with a recognisable header row it is read by splitting
-- on runs of two or more spaces; where it starts with a title and a rule of dashes instead, the
-- loader does not read it. See lib.sh.
SELECT
    '__SURVEY__' AS survey,
    '__DIMENSION__' AS dimension,
    f[1] AS code,
    f[2] AS name,
    CAST(arrayMap(i -> (hdr[i], f[i]),
                  arrayFilter(i -> f[i] != '', range(3, least(length(hdr), length(f)) + 1))),
         'Map(String, String)') AS attrs
FROM (
    SELECT __HEADER__ AS hdr,
           arrayMap(x -> trim(both ' ' FROM x), __SPLIT__) AS f
    FROM file('__FILE__', LineAsString)
    WHERE length(line) > 1 AND f[1] != hdr[1]
)
WHERE code != ''

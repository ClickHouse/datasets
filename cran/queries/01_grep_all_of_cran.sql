-- Grep every line of every R package at once.
--
-- This is the thing the dataset is for. `eval(parse(text = ...))` is R's `eval` of a string -
-- the construct every style guide warns about, because it turns data into code - and this finds
-- every package that still does it, with the line and the file it is on.
--
-- No index, and none is needed: three hundred million lines is a scan, and a scan of one well
-- compressed column at this size is seconds. Change the pattern and ask something else; that is
-- the whole point.
SELECT
    package,
    path,
    line_number,
    trim(BOTH ' ' FROM line) AS code
FROM cran_lines
WHERE path LIKE 'R/%'
  AND line LIKE '%eval(parse(%'
  AND line NOT LIKE '%#%eval(parse(%'          -- not the ones warning against it in a comment
ORDER BY package, path, line_number
LIMIT 1000;

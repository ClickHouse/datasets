-- SeriesRegister.txt -> rows of bea_series.
--
-- Six columns and a header line to skip. `SeriesCodeParents` is the word 'NONE' where there is
-- no parent and a pipe-separated list where there is more than one: 332 of the 10,750 series
-- roll up into several aggregates at once. Reading it as a single code leaves those 332 pointing
-- at a parent that does not exist, which is what the monitor caught.
SELECT
    trim(both ' ' FROM c1) AS series,
    trim(both ' ' FROM c2) AS label,
    trim(both ' ' FROM c3) AS metric,
    trim(both ' ' FROM c4) AS calculation,
    toInt8OrZero(trim(both ' ' FROM c5)) AS default_scale,
    if(trim(both ' ' FROM c7) = 'NONE', [],
       splitByChar('|', trim(both ' ' FROM c7))) AS parents
FROM file('__FILE__', CSV,
     'c1 String, c2 String, c3 String, c4 String, c5 String, c6 String, c7 String')
WHERE series != '' AND series != '%SeriesCode'
SETTINGS input_format_csv_skip_first_lines = 1

-- TablesRegister.txt -> rows of bea_tables. Two columns, one header line.
SELECT
    trim(both ' ' FROM c1) AS table_id,
    trim(both ' ' FROM c2) AS table_title
FROM file('__FILE__', CSV, 'c1 String, c2 String')
WHERE table_id != '' AND table_id != 'TableId'
SETTINGS input_format_csv_skip_first_lines = 1

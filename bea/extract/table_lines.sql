-- SeriesRegister.txt -> rows of bea_table_lines.
--
-- The sixth column is a pipe-separated list of `TableId:LineNo` - 'T10705:4|T11705:6' - because
-- a series can be printed on several tables. Splitting it is what makes "give me table 1.1.5 as
-- BEA prints it" a join rather than a parsing exercise in the application.
SELECT
    splitByChar(':', pair)[1] AS table_id,
    toUInt16OrZero(splitByChar(':', pair)[2]) AS line_no,
    series
FROM (
    SELECT trim(both ' ' FROM c1) AS series,
           arrayJoin(splitByChar('|', trim(both ' ' FROM c6))) AS pair
    FROM file('__FILE__', CSV,
         'c1 String, c2 String, c3 String, c4 String, c5 String, c6 String, c7 String')
    SETTINGS input_format_csv_skip_first_lines = 1
)
WHERE table_id != '' AND line_no > 0 AND series != '%SeriesCode'

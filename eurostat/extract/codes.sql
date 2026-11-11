-- One Eurostat SDMX code list, as TSV -> rows of eurostat_codes.
--
-- Two columns, code and label, with no header, and CRLF line endings - which ClickHouse's
-- TabSeparated reader refuses outright rather than tolerating, so the setting is not optional:
-- "You have carriage return (\r, 0x0D, ASCII 13) at end of first row". The dimension name comes
-- from the request rather than from the file.
SELECT
    lower('__DIMENSION__') AS dimension,
    trim(both ' ' FROM c1) AS code,
    trim(both ' ' FROM c2) AS label
FROM file('__FILE__', TSV, 'c1 String, c2 String')
WHERE code != ''
SETTINGS input_format_tsv_crlf_end_of_line = 1

-- One BLS .aspect file -> rows of bls_aspects.
--
-- The same shape as a data file with one extra column, and read the same way: the structure is
-- built from the header so the column order is the file's rather than a guess, every source
-- column is a String prefixed `c_` so no output alias shadows its own input, and the padding
-- comes off with trim.
--
-- `value` stays a String here. The CPI's seasonal-adjustment aspects are not numbers.
SELECT
    '__SURVEY__' AS survey,
    trim(both ' ' FROM c_series_id) AS series_id,
    toUInt16OrZero(trim(both ' ' FROM c_year)) AS year,
    trim(both ' ' FROM c_period) AS period,
    trim(both ' ' FROM c_aspect_type) AS aspect,
    trim(both ' ' FROM c_value) AS value,
    __FOOTNOTE__ AS footnotes
FROM file('__FILE__', TSV, '__STRUCT__')
SETTINGS input_format_tsv_skip_first_lines = 1,
         input_format_tsv_crlf_end_of_line = 1,
         input_format_tsv_allow_variable_number_of_columns = 1

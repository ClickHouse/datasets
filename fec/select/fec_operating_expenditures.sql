-- oppexp is the odd one out twice over. Its date is MM/DD/YYYY with slashes, where the
-- contribution files write MMDDYYYY with none; and the published header file declares 25
-- columns while every oppexp file from 2004 to 2026 actually has 26. The extra one is
-- undocumented and unused here, and is skipped by
-- input_format_tsv_allow_variable_number_of_columns rather than by padding the structure out
-- with a column nobody can name.
SELECT {cycle:UInt16} AS cycle, c1 AS cmte_id, c2 AS amendment, toUInt16OrZero(c3) AS report_year,
       c4 AS report_type, c5 AS image_num, c6 AS line_num, c7 AS form_type, c8 AS schedule_type,
       c9 AS name, c10 AS city, c11 AS state, c12 AS zip,
       toDate32OrZero(multiIf(
           match(c13, '^[0-9]{2}/[0-9]{2}/[0-9]{4}$'),
               concat(substring(c13,7,4),'-',substring(c13,1,2),'-',substring(c13,4,2)),
           match(c13, '^[0-9]{8}$'),
               concat(substring(c13,5,4),'-',substring(c13,1,2),'-',substring(c13,3,2)),
           '')) AS date,
       toDecimal64OrZero(c14, 2) AS amount,
       c15 AS primary_general, c16 AS purpose, c17 AS category, c18 AS category_desc,
       c19 AS memo_code, c20 AS memo_text, c21 AS entity_type,
       toUInt64OrZero(c22) AS sub_id, toUInt64OrZero(c23) AS file_num,
       c24 AS tran_id, c25 AS back_ref_tran_id
FROM table

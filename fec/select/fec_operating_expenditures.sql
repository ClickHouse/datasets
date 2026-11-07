-- oppexp puts the date at column 13 and files amounts to the cent.
SELECT {cycle:UInt16} AS cycle, c1 AS cmte_id, c2 AS amendment, toUInt16OrZero(c3) AS report_year,
       c4 AS report_type, c5 AS image_num, c6 AS line_num, c7 AS form_type, c8 AS schedule_type,
       c9 AS name, c10 AS city, c11 AS state, c12 AS zip,
       toDate32OrZero(if(match(c13, '^[0-9]{8}$'),
           concat(substring(c13,5,4),'-',substring(c13,1,2),'-',substring(c13,3,2)), '')) AS date,
       toDecimal64OrZero(c14, 2) AS amount,
       c15 AS primary_general, c16 AS purpose, c17 AS category, c18 AS category_desc,
       c19 AS memo_code, c20 AS memo_text, c21 AS entity_type,
       toUInt64OrZero(c22) AS sub_id, toUInt64OrZero(c23) AS file_num,
       c24 AS tran_id, c25 AS back_ref_tran_id
FROM table

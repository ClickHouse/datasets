SELECT {cycle:UInt16} AS cycle, c1 AS cmte_id, c2 AS amendment, c3 AS report_type,
       c4 AS primary_general, c5 AS image_num, c6 AS transaction_type, c7 AS entity_type,
       c8 AS name, c9 AS city, c10 AS state, c11 AS zip, c12 AS employer, c13 AS occupation,
       toDate32OrZero(if(match(c14, '^[0-9]{8}$'), concat(substring(c14,5,4),'-',substring(c14,1,2),'-',substring(c14,3,2)), '')) AS date, toInt64OrZero(c15) AS amount, c16 AS other_id, c17 AS cand_id,
       c18 AS tran_id, toUInt64OrZero(c19) AS file_num, c20 AS memo_code, c21 AS memo_text,
       toUInt64OrZero(c22) AS sub_id
FROM table

SELECT {cycle:UInt16} AS cycle, c1 AS cand_id, c2 AS name, c3 AS party,
       toUInt16OrZero(c4) AS election_year, c5 AS office_state, c6 AS office, c7 AS district,
       c8 AS incumbent_challenger, c9 AS status, c10 AS principal_committee,
       c11 AS street1, c12 AS street2, c13 AS city, c14 AS state, c15 AS zip
FROM table

SELECT {cycle:UInt16} AS cycle, c1 AS cand_id, toUInt16OrZero(c2) AS cand_election_year,
       toUInt16OrZero(c3) AS fec_election_year, c4 AS cmte_id, c5 AS committee_type,
       c6 AS designation, toUInt64OrZero(c7) AS linkage_id
FROM table

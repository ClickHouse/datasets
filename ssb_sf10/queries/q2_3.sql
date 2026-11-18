-- SSB Q2.3: star-join form over the normalized tables.
SELECT sum(LO_REVENUE), D_YEAR, P_BRAND
FROM ssb_sf10_lineorder, ssb_sf10_date, ssb_sf10_part, ssb_sf10_supplier
WHERE LO_ORDERDATE = D_DATEKEY AND LO_PARTKEY = P_PARTKEY AND LO_SUPPKEY = S_SUPPKEY AND P_BRAND = 'MFGR#2221' AND S_REGION = 'EUROPE'
GROUP BY D_YEAR, P_BRAND
ORDER BY D_YEAR, P_BRAND;

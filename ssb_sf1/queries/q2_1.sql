-- SSB Q2.1: star-join form over the normalized tables.
SELECT sum(LO_REVENUE), D_YEAR, P_BRAND
FROM ssb_sf1_lineorder, ssb_sf1_date, ssb_sf1_part, ssb_sf1_supplier
WHERE LO_ORDERDATE = D_DATEKEY AND LO_PARTKEY = P_PARTKEY AND LO_SUPPKEY = S_SUPPKEY AND P_CATEGORY = 'MFGR#12' AND S_REGION = 'AMERICA'
GROUP BY D_YEAR, P_BRAND
ORDER BY D_YEAR, P_BRAND;

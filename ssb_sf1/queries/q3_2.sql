-- SSB Q3.2: star-join form over the normalized tables.
SELECT C_CITY, S_CITY, D_YEAR, sum(LO_REVENUE) AS revenue
FROM ssb_sf1_customer, ssb_sf1_lineorder, ssb_sf1_supplier, ssb_sf1_date
WHERE LO_CUSTKEY = C_CUSTKEY AND LO_SUPPKEY = S_SUPPKEY AND LO_ORDERDATE = D_DATEKEY AND C_NATION = 'UNITED STATES' AND S_NATION = 'UNITED STATES' AND D_YEAR >= 1992 AND D_YEAR <= 1997
GROUP BY C_CITY, S_CITY, D_YEAR
ORDER BY D_YEAR ASC, revenue DESC;

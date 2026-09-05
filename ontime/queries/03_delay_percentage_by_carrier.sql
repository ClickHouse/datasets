-- Q6: Percentage of flights delayed more than 10 minutes by carrier, 2000-2008.
SELECT IATA_CODE_Reporting_Airline AS Carrier, avg(DepDelay > 10) * 100 AS c3 FROM ontime WHERE Year >= 2000 AND Year <= 2008 GROUP BY Carrier ORDER BY c3 DESC;

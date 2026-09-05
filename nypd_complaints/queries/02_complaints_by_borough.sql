-- Total complaints by borough.
SELECT borough, count() AS complaints, bar(complaints, 0, 3000000, 60) FROM nypd_complaints GROUP BY borough ORDER BY complaints DESC;

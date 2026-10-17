-- Which variables each vintage has, and which it does not. The dataset's own record of the
-- questionnaire changing underneath it.
--
-- ST became STATE in 2023; RELP became RELSHIPP in 2019 and the relationship categories changed
-- with it; JWTR became JWTRNS; ACCESS became ACCESSINET; MLPI and MLPK merged into MLPIK. None
-- of those are merged in the data, because a rename that also changes the code list is not a
-- rename - so this is how you find out what a vintage actually has before querying it.
SELECT name,
       groupArray(vintage) AS vintages,
       any(description) AS description
FROM (SELECT DISTINCT vintage, name, description
      FROM acs_pums_variables FINAL
      WHERE record_type = 'person' AND period = '1-Year'
      ORDER BY name, vintage)
GROUP BY name
HAVING length(vintages) < (SELECT uniqExact(vintage) FROM acs_pums_variables FINAL WHERE period = '1-Year')
ORDER BY name;

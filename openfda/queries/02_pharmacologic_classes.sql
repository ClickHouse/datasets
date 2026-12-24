-- The pharmacologic classes named most often in adverse event reports.
--
-- This is the query of the article that brought this dataset here (justni.com, "Normalizing repeated JSON
-- fields from FDA drug data"). The classes are stored once for each product, not in every report.
SELECT arrayJoin(pharm_class_epc) AS class, sum(drugs) AS mentions, sum(suspected) AS as_suspect
FROM openfda_drug_products AS p
INNER JOIN
(
    SELECT openfda_id, count() AS drugs, countIf(role = 'Suspect') AS suspected
    FROM openfda_drug_event_drugs
    WHERE openfda_id != 0
    GROUP BY openfda_id
) AS d ON d.openfda_id = p.id
GROUP BY class
ORDER BY mentions DESC
LIMIT 1000;

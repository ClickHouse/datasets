-- Reactions reported unusually often with a drug: the proportional reporting ratio, for semaglutide.
--
-- The ratio compares the share of a reaction among the reports that suspect the drug with its share among
-- all reports. It finds what to look at, and proves nothing: it follows publicity, lawsuits and what the
-- drug is taken for as much as what the drug does.
WITH
    suspected AS
    (
        SELECT DISTINCT safety_report_id FROM openfda_drug_event_drugs
        WHERE role = 'Suspect' AND active_substance = 'SEMAGLUTIDE'
    ),
    (SELECT count() FROM suspected) AS drug_reports,
    (SELECT count() FROM openfda_drug_events) AS all_reports
SELECT
    reaction,
    uniqExactIf(safety_report_id, safety_report_id IN (suspected)) AS with_the_drug,
    uniqExact(safety_report_id) AS with_any_drug,
    round((with_the_drug / drug_reports) / (with_any_drug / all_reports), 1) AS reporting_ratio
FROM openfda_drug_event_reactions
GROUP BY reaction
HAVING with_the_drug >= 50
ORDER BY reporting_ratio DESC
LIMIT 1000;

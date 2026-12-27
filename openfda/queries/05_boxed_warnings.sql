-- Drug labels whose boxed warning, the strongest FDA requires, mentions suicide.
SELECT
    l.openfda.brand_name[1] AS brand,
    l.openfda.generic_name[1] AS generic,
    l.openfda.manufacturer_name[1] AS manufacturer,
    l.effective_time,
    left(s.text, 300) AS warning
FROM openfda_drug_label_sections AS s
INNER JOIN openfda_drug_labels AS l ON l.set_id = s.set_id
WHERE s.section = 'boxed_warning' AND hasAnyTokens(s.text, ['suicidal', 'suicidality', 'suicide']) AND brand != ''
ORDER BY brand, manufacturer, s.set_id
LIMIT 1000;

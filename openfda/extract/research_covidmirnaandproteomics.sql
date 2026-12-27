-- research/covidmirnaandproteomics: one record per sample, with its thousands of measurements, to one row each.
INSERT INTO out_covid_omics
SELECT sample_id, severity, sex, age, qc_control, toInt64OrNull(r.positive_control),
    m.1, m.2, m.3, m.4, toInt64OrNull(m.5), toFloat64OrNull(m.6)
FROM r ARRAY JOIN arrayConcat(
    arrayMap(x -> ('mirna', x.name, '', '', x.raw_value, x.processed_value), mirnas),
    arrayMap(x -> ('housekeeping_gene', x.name, '', '', x.raw_value, x.processed_value), housekeeping_gene_controls),
    arrayMap(x -> ('plant_gene', x.name, '', '', x.raw_value, ''), plant_gene_controls),
    arrayMap(x -> ('protein', x.protein_symbol, x.uni_prot_id, x.olink_id, '', x.value), proteins)) AS m;

-- drug/event: one file of FAERS reports in `r` (see structure in lib.sh) to four tables.
CREATE FUNCTION fda_unit AS c -> transform(c, ['001', '002', '003', '004'], ['kg', 'g', 'mg', 'µg'], c);
CREATE FUNCTION fda_time AS c -> transform(c,
    ['800', '801', '802', '803', '804', '805', '806', '807', '810', '811', '812', '813'],
    ['Decade', 'Year', 'Month', 'Week', 'Day', 'Hour', 'Minute', 'Trimester', 'Cyclical', 'Trimester', 'As necessary', 'Total'], c);
CREATE FUNCTION fda_yes AS c -> transform(c, ['1', '2', '3'], ['Yes', 'No', 'Unknown'], c);

INSERT INTO out_drug_events
SELECT
    safetyreportid AS safety_report_id,
    CAST(if(safetyreportversion = '', '0', safetyreportversion), 'UInt16') AS version,
    fda_date(receivedate) AS receive_date,
    fda_date(receiptdate) AS receipt_date,
    fda_date(transmissiondate) AS transmission_date,
    transform(reporttype, ['1', '2', '3', '4'], ['Spontaneous', 'Report from study', 'Other', 'Not available to sender (unknown)'], reporttype) AS report_type,
    primarysourcecountry AS primary_source_country,
    occurcountry AS occur_country,
    fda_flag(r.serious) AS serious,
    fda_flag(seriousnessdeath) AS seriousness_death,
    fda_flag(seriousnesslifethreatening) AS seriousness_life_threatening,
    fda_flag(seriousnesshospitalization) AS seriousness_hospitalization,
    fda_flag(seriousnessdisabling) AS seriousness_disabling,
    fda_flag(seriousnesscongenitalanomali) AS seriousness_congenital_anomaly,
    fda_flag(seriousnessother) AS seriousness_other,
    transform(fulfillexpeditecriteria, ['1', '2'], ['Yes', 'No'], fulfillexpeditecriteria) AS expedited,
    companynumb AS company_number,
    authoritynumb AS authority_number,
    duplicate = '1' AS is_duplicate,
    CAST(arrayMap(x -> (JSONExtractString(x, 'duplicatesource'), JSONExtractString(x, 'duplicatenumb')),
        if(startsWith(reportduplicate, '{'), [reportduplicate], JSONExtractArrayRaw(reportduplicate))),
        'Array(Tuple(source LowCardinality(String), number String))') AS duplicates,
    primarysource.reportercountry AS reporter_country,
    transform(primarysource.qualification, ['1', '2', '3', '4', '5'],
        ['Physician', 'Pharmacist', 'Other health professional', 'Lawyer', 'Consumer or non-health professional'], primarysource.qualification) AS reporter_qualification,
    primarysource.literaturereference AS literature_reference,
    r.sender.senderorganization AS sender,
    transform(r.sender.sendertype, ['2'], ['Regulatory authority'], r.sender.sendertype) AS sender_type,
    fda_float(patient.patientonsetage) AS patient_age,
    fda_time(patient.patientonsetageunit) AS patient_age_unit,
    transform(patient.patientagegroup, ['1', '2', '3', '4', '5', '6'],
        ['Neonate', 'Infant', 'Child', 'Adolescent', 'Adult', 'Elderly'], patient.patientagegroup) AS patient_age_group,
    transform(patient.patientsex, ['0', '1', '2'], ['Unknown', 'Male', 'Female'], patient.patientsex) AS patient_sex,
    fda_float(patient.patientweight) AS patient_weight,
    patient.patientdeath.patientdeathdate AS patient_death_date,
    patient.summary.narrativeincludeclinical AS summary
FROM r;

INSERT INTO out_drug_event_reactions
SELECT safetyreportid AS safety_report_id, fda_date(receivedate) AS receive_date, n,
    x.reactionmeddrapt AS reaction, x.reactionmeddraversionpt AS meddra_version,
    transform(x.reactionoutcome, ['1', '2', '3', '4', '5', '6'],
        ['Recovered/resolved', 'Recovering/resolving', 'Not recovered/not resolved',
         'Recovered/resolved with sequelae (consequent health issues)', 'Fatal', 'Unknown'], x.reactionoutcome) AS outcome
FROM r ARRAY JOIN patient.reaction AS x, arrayEnumerate(patient.reaction) AS n;

CREATE TABLE d ENGINE = Memory AS
SELECT safetyreportid, receivedate, n, x, cityHash64(x.openfda) AS raw_id
FROM r ARRAY JOIN patient.drug AS x, arrayEnumerate(patient.drug) AS n;

-- Each distinct block is parsed once: they are nine tenths of the source. The strict JSON settings reach
-- only the format, so the keys are checked here.
CREATE TABLE b ENGINE = Memory AS
SELECT raw_id, o, JSONExtract(o, 'Tuple(application_number Array(String), brand_name Array(String), generic_name Array(String),
    manufacturer_name Array(String), product_ndc Array(String), product_type Array(LowCardinality(String)),
    route Array(LowCardinality(String)), substance_name Array(String), rxcui Array(String), spl_id Array(String),
    spl_set_id Array(String), package_ndc Array(String), nui Array(String), pharm_class_epc Array(LowCardinality(String)),
    pharm_class_moa Array(LowCardinality(String)), pharm_class_pe Array(LowCardinality(String)),
    pharm_class_cs Array(LowCardinality(String)), unii Array(String))') AS p, cityHash64(p) AS id
FROM (SELECT raw_id, any(x.openfda) AS o FROM d WHERE length(JSONExtractKeys(x.openfda)) > 0 GROUP BY raw_id);
SELECT throwIf(count() > 0, 'unknown key in an openfda block') FROM b ARRAY JOIN JSONExtractKeys(o) AS k
WHERE k NOT IN (SELECT arrayJoin(tupleNames(p)) FROM b) FORMAT Null;
INSERT INTO out_drug_products SELECT id, untuple(q) FROM (SELECT id, any(p) AS q FROM b GROUP BY id);

INSERT INTO out_drug_event_drugs
SELECT
    safetyreportid AS safety_report_id,
    fda_date(receivedate) AS receive_date,
    n,
    transform(x.drugcharacterization, ['1', '2', '3'], ['Suspect', 'Concomitant', 'Interacting'], x.drugcharacterization) AS role,
    x.medicinalproduct AS medicinal_product,
    x.activesubstance.activesubstancename AS active_substance,
    b.id AS openfda_id,
    x.drugindication AS indication,
    x.drugdosagetext AS dosage_text,
    fda_float(x.drugstructuredosagenumb) AS dose,
    fda_unit(x.drugstructuredosageunit) AS dose_unit,
    fda_float(x.drugseparatedosagenumb) AS doses_per_interval,
    fda_float(x.drugintervaldosageunitnumb) AS dose_interval,
    fda_time(x.drugintervaldosagedefinition) AS dose_interval_unit,
    fda_float(x.drugcumulativedosagenumb) AS cumulative_dose,
    fda_unit(x.drugcumulativedosageunit) AS cumulative_dose_unit,
    x.drugdosageform AS dosage_form,
    transform(x.drugadministrationroute, arrayMap(i -> leftPad(toString(i), 3, '0'), range(1, 68)),
        ['Auricular (otic)', 'Buccal', 'Cutaneous', 'Dental', 'Endocervical', 'Endosinusial', 'Endotracheal', 'Epidural',
         'Extra-amniotic', 'Hemodialysis', 'Intra corpus cavernosum', 'Intra-amniotic', 'Intra-arterial', 'Intra-articular',
         'Intra-uterine', 'Intracardiac', 'Intracavernous', 'Intracerebral', 'Intracervical', 'Intracisternal', 'Intracorneal',
         'Intracoronary', 'Intradermal', 'Intradiscal (intraspinal)', 'Intrahepatic', 'Intralesional', 'Intralymphatic',
         'Intramedullar (bone marrow)', 'Intrameningeal', 'Intramuscular', 'Intraocular', 'Intrapericardial', 'Intraperitoneal',
         'Intrapleural', 'Intrasynovial', 'Intratumor', 'Intrathecal', 'Intrathoracic', 'Intratracheal', 'Intravenous bolus',
         'Intravenous drip', 'Intravenous (not otherwise specified)', 'Intravesical', 'Iontophoresis', 'Nasal',
         'Occlusive dressing technique', 'Ophthalmic', 'Oral', 'Oropharingeal', 'Other', 'Parenteral', 'Periarticular',
         'Perineural', 'Rectal', 'Respiratory (inhalation)', 'Retrobulbar', 'Subconjunctival', 'Subcutaneous', 'Subdermal',
         'Sublingual', 'Topical', 'Transdermal', 'Transmammary', 'Transplacental', 'Unknown', 'Urethral', 'Vaginal'],
        x.drugadministrationroute) AS route,
    x.drugstartdate AS start_date,
    x.drugenddate AS end_date,
    fda_float(x.drugtreatmentduration) AS treatment_duration,
    fda_time(x.drugtreatmentdurationunit) AS treatment_duration_unit,
    transform(x.actiondrug, ['1', '2', '3', '4', '5', '6'],
        ['Drug withdrawn', 'Dose reduced', 'Dose increased', 'Dose not changed', 'Unknown', 'Not applicable'], x.actiondrug) AS action_taken,
    transform(x.drugadditional, ['1', '2', '3'], ['Yes', 'No', 'Does not apply'], x.drugadditional) AS dechallenge,
    fda_yes(x.drugrecurreadministration) AS rechallenge,
    arrayMap(y -> (y.drugrecuractionmeddraversion, y.drugrecuraction), x.drugrecurrence) AS recurrences,
    x.drugauthorizationnumb AS authorization_number,
    x.drugbatchnumb AS batch_number
FROM d LEFT ANY JOIN b USING (raw_id);

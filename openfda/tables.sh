# Which tables each endpoint of openFDA fills. The three of openfda_enforcement and the four of
# openfda_tobacco_research are loaded together, since they share a table.
declare -A OPENFDA_TABLES=(
    [animalandveterinary/event]=openfda_animal_events
    [cosmetic/event]=openfda_cosmetic_events
    [device/510k]=openfda_device_510k
    [device/classification]=openfda_device_classification
    [device/covid19serology]=openfda_covid_serology
    [device/enforcement]=openfda_enforcement
    [device/event]="openfda_device_events openfda_device_event_devices openfda_device_event_patients openfda_device_event_texts"
    [device/pma]=openfda_device_pma
    [device/recall]=openfda_device_recalls
    [device/registrationlisting]=openfda_device_registrations
    [device/udi]=openfda_device_udi
    [drug/drugsfda]=openfda_drugsfda
    [drug/enforcement]=openfda_enforcement
    [drug/event]="openfda_drug_events openfda_drug_event_drugs openfda_drug_event_reactions openfda_drug_products"
    [drug/label]="openfda_drug_labels openfda_drug_label_sections"
    [drug/ndc]=openfda_drug_ndc
    [drug/orangebook]=openfda_drug_orange_book
    [drug/shortages]=openfda_drug_shortages
    [food/enforcement]=openfda_enforcement
    [food/event]=openfda_food_events
    [other/historicaldocument]=openfda_historical_documents
    [other/nsde]=openfda_drug_nsde
    [other/substance]=openfda_substances
    [other/unii]=openfda_unii
    [research/covidmirnaandproteomics]=openfda_covid_omics
    [research/tobaccodigitalads]=openfda_tobacco_research
    [research/tobaccoharmmenthol]=openfda_tobacco_research
    [research/tobaccopreventionads]=openfda_tobacco_research
    [research/tobaccosmokefree]=openfda_tobacco_research
    [tobacco/problem]=openfda_tobacco_problems
    [transparency/crl]=openfda_complete_response_letters
)

-- openFDA animalandveterinary/event: one row per adverse event report about a veterinary drug.
ATTACH TABLE datasets.openfda_animal_events UUID '7d436eaa-8565-5aef-84b0-5f83032ee97b'
(
    unique_aer_id_number String COMMENT 'For the purposes of OpenFDA, this number represents a unique report identification number documented in the FDA CVM database',
    reaction Array(Tuple(
        veddra_version Nullable(UInt32),
        veddra_term_code LowCardinality(String),
        veddra_term_name LowCardinality(String),
        number_of_animals_affected Nullable(UInt32),
        accuracy LowCardinality(String))) COMMENT 'Information about the reaction involved in the adverse event',
    original_receive_date Nullable(Date32) COMMENT 'The date of the first receipt of information by the MAH responsible for reporting the adverse event to the FDA',
    number_of_animals_affected Nullable(UInt32) COMMENT 'Total number of animals affected by the adverse event, whether through direct or indirect exposure (e.g. treated during pregnancy or lactation, commingled, infection spread, etc.)',
    primary_reporter LowCardinality(String) COMMENT 'The person or organization who holds or provides the most pertinent information related to the adverse event report',
    number_of_animals_treated Nullable(UInt32) COMMENT 'Number of animals being treated directly by the veterinary medicinal product',
    drug Array(Tuple(
        route LowCardinality(String),
        used_according_to_label Nullable(Bool),
        off_label_use String,
        lot_number String,
        brand_name LowCardinality(String),
        dosage_form LowCardinality(String),
        manufacturer Tuple(
            name LowCardinality(String),
            registration_number LowCardinality(String)),
        atc_vet_code LowCardinality(String),
        active_ingredients Array(Tuple(
            name LowCardinality(String),
            dose Tuple(
                numerator LowCardinality(String),
                numerator_unit LowCardinality(String),
                denominator LowCardinality(String),
                denominator_unit LowCardinality(String)))),
        first_exposure_date LowCardinality(String),
        last_exposure_date LowCardinality(String),
        administered_by LowCardinality(String),
        dose Tuple(
            numerator LowCardinality(String),
            numerator_unit LowCardinality(String),
            denominator LowCardinality(String),
            denominator_unit LowCardinality(String)),
        frequency_of_administration Tuple(
            value LowCardinality(String),
            unit LowCardinality(String)),
        lot_expiration LowCardinality(String),
        previous_exposure_to_drug Nullable(Bool),
        product_ndc LowCardinality(String),
        previous_ae_to_drug Nullable(Bool),
        number_of_defective_items Nullable(Float64),
        number_of_items_returned Nullable(Float64),
        manufacturing_date Nullable(Date32),
        ae_abated_after_stopping_drug Nullable(Bool),
        ae_reappeared_after_resuming_drug Nullable(Bool))),
    health_assessment_prior_to_exposure Tuple(
        assessed_by LowCardinality(String),
        condition LowCardinality(String)) COMMENT 'Veterinarian’s assessment of the health status of the animal(s) involved in the adverse event prior to exposure',
    onset_date LowCardinality(String) COMMENT 'The date (day, month or year) of the onset of the adverse event, as YYYYMMDD, YYYYMM or YYYY',
    foreign_or_domestic LowCardinality(String) COMMENT 'A flag indicating whether the product is foreign or domestic',
    report_id LowCardinality(String) COMMENT 'This field is used for the sender to identify additional information that may be used to process the information into their IT systems',
    animal Tuple(
        species LowCardinality(String),
        gender LowCardinality(String),
        reproductive_status LowCardinality(String),
        female_animal_physiological_status LowCardinality(String),
        age Tuple(
            min LowCardinality(String),
            unit LowCardinality(String),
            qualifier LowCardinality(String),
            max LowCardinality(String)),
        weight Tuple(
            min String,
            unit LowCardinality(String),
            qualifier LowCardinality(String),
            max LowCardinality(String)),
        breed Tuple(
            is_crossbred LowCardinality(String),
            breed_component String)) COMMENT 'Animal(s) involved in the adverse drug event',
    type_of_information LowCardinality(String) COMMENT 'A list of values regarding the type of information in the report',
    outcome Array(Tuple(
        medical_status LowCardinality(String),
        number_of_animals_affected Nullable(UInt32))) COMMENT 'This is the medical status of the animal(s) affected in the adverse event report at the time the adverse event is reported',
    time_between_exposure_and_onset LowCardinality(String) COMMENT 'The length of time between the first exposure to the veterinary medicinal product and the onset of the adverse event',
    treated_for_ae Nullable(Bool) COMMENT 'A list of values (T or F) describing whether or not the human or animal affected received treatment in response to the adverse event',
    duration Tuple(
        value LowCardinality(String),
        unit LowCardinality(String)) COMMENT 'The actual or approximate time the adverse event lasted',
    secondary_reporter LowCardinality(String) COMMENT 'A person or organization who also possesses pertinent information related to the adverse event report e.g. if the primary reporter is a veterinarian, the secondary reporter may be the animal owner',
    serious_ae Nullable(Bool) COMMENT 'A list of values (Yes or No) characterizing the seriousness of the adverse event'
)
ENGINE = MergeTree
ORDER BY unique_aer_id_number
SETTINGS disk = 'datasets', refresh_parts_interval = 21600;

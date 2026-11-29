-- Every insertion (intercalation) battery electrode the Materials Project has computed: a host
-- framework, a working ion (Li, Na, Mg, Ca, Zn, K, ...), and the voltage profile of inserting that ion,
-- from the fully charged to the fully discharged material. From the `insertion-electrodes` Delta table.
--
-- One row per electrode; `steps` is the voltage profile, one element per two-phase step between
-- adjacent stable compositions. Capacities and energies are per mass or volume of the discharged
-- electrode material.
ATTACH TABLE datasets.materials_project_insertion_electrodes UUID '9b115aaf-55d4-5a0f-8ba1-f3297c38ff2b'
(
    working_ion LowCardinality(String) COMMENT 'The inserted ion: Li, Na, Mg, Ca, Zn, K, Al, ...',
    battery_formula String COMMENT 'Range of the working ion over the framework, e.g. Li0-2FePO4F',
    framework_formula String COMMENT 'The host without the working ion',
    framework Map(String, Float64) COMMENT 'Composition of the framework',
    chemsys String,
    elements Array(LowCardinality(String)),
    nelements UInt8,
    formula_anonymous LowCardinality(String),
    formula_charge String COMMENT 'Fully charged (ion-poor) composition',
    formula_discharge String COMMENT 'Fully discharged (ion-rich) composition',
    id_charge String COMMENT 'Material id of the charged end member',
    id_discharge String COMMENT 'Material id of the discharged end member',
    material_ids Array(String) COMMENT 'Every material on the voltage profile',
    num_steps UInt16 COMMENT 'Number of voltage steps',
    max_voltage_step Nullable(Float64) COMMENT 'Largest voltage jump between steps, V',
    average_voltage Nullable(Float64) COMMENT 'V vs the working-ion metal',
    capacity_grav Nullable(Float64) COMMENT 'mAh/g',
    capacity_vol Nullable(Float64) COMMENT 'mAh/cm3',
    energy_grav Nullable(Float64) COMMENT 'Specific energy, Wh/kg',
    energy_vol Nullable(Float64) COMMENT 'Energy density, Wh/l',
    max_delta_volume Nullable(Float64) COMMENT 'Largest volume change over the profile, fraction',
    fraca_charge Nullable(Float64) COMMENT 'Atomic fraction of the working ion when charged',
    fraca_discharge Nullable(Float64),
    stability_charge Nullable(Float64) COMMENT 'Energy above hull of the charged material, eV/atom',
    stability_discharge Nullable(Float64),
    steps Array(Tuple(
        formula_charge String, formula_discharge String, id_charge String, id_discharge String,
        average_voltage Float64, capacity_grav Float64, capacity_vol Float64,
        energy_grav Float64, energy_vol Float64, max_delta_volume Float64,
        stability_charge Float64, stability_discharge Float64)) COMMENT 'The voltage profile, one element per step (adj_pairs)',
    warnings Array(String),
    last_updated DateTime64(6, 'UTC')
)
ENGINE = MergeTree
ORDER BY (working_ion, id_charge, id_discharge)
SETTINGS disk = 'datasets', refresh_parts_interval = 21600;

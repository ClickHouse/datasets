-- The full elastic tensor of every Materials Project material that has one (about 13 k), computed by
-- finite differences on strained cells, with the moduli, sound velocities, Debye temperature and
-- thermal conductivity estimates derived from it. From the `elasticity` Delta table.
--
-- Tensors are 6x6 in Voigt notation, GPa; `_ieee` is the tensor rotated into the IEEE standard
-- orientation, which is the one to compare across materials. The raw strain/stress fitting data
-- (`fitting_data`) is not loaded, nor is `young_modulus`, which is null in every row of the
-- 2026.09.28 build (Young's modulus follows from the bulk and shear moduli: 9KG/(3K+G)).
ATTACH TABLE datasets.materials_project_elasticity UUID '8256cc7a-75a1-5bde-a476-c5f1c65870ba'
(
    material_id String COMMENT 'Materials Project id, alphabetical form',
    legacy_material_id String COMMENT 'Integer form, e.g. mp-149, where one exists',
    formula_pretty String,
    chemsys String,
    elements Array(LowCardinality(String)),
    nsites UInt32,
    crystal_system LowCardinality(String),
    spacegroup_symbol LowCardinality(String),
    spacegroup_number UInt16,
    density Float64 COMMENT 'g/cm3',
    elastic_tensor Array(Array(Float64)) COMMENT '6x6 stiffness tensor C_ij, GPa, as computed',
    elastic_tensor_ieee Array(Array(Float64)) COMMENT '6x6 stiffness tensor in the IEEE orientation, GPa',
    compliance_tensor_ieee Array(Array(Float64)) COMMENT '6x6 compliance tensor S_ij, 1/TPa',
    bulk_modulus_voigt Nullable(Float64) COMMENT 'GPa',
    bulk_modulus_reuss Nullable(Float64),
    bulk_modulus_vrh Nullable(Float64) COMMENT 'Voigt-Reuss-Hill average',
    shear_modulus_voigt Nullable(Float64),
    shear_modulus_reuss Nullable(Float64),
    shear_modulus_vrh Nullable(Float64),
    universal_anisotropy Nullable(Float64),
    homogeneous_poisson Nullable(Float64),
    debye_temperature Nullable(Float64) COMMENT 'K',
    sound_velocity_transverse Nullable(Float64) COMMENT 'm/s',
    sound_velocity_longitudinal Nullable(Float64),
    sound_velocity_snyder_acoustic Nullable(Float64),
    sound_velocity_snyder_optical Nullable(Float64),
    sound_velocity_snyder_total Nullable(Float64),
    thermal_conductivity_clarke Nullable(Float64) COMMENT 'W/(m K), Clarke model',
    thermal_conductivity_cahill Nullable(Float64) COMMENT 'W/(m K), Cahill model',
    fitting_method LowCardinality(String),
    state LowCardinality(String) COMMENT 'successful, or the reason it is not',
    warnings Array(String),
    deprecated Bool,
    last_updated DateTime64(6, 'UTC'),
    license LowCardinality(String)
)
ENGINE = MergeTree
ORDER BY material_id
SETTINGS disk = 'datasets', refresh_parts_interval = 21600;

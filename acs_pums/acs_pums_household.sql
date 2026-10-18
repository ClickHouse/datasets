-- American Community Survey Public Use Microdata Sample: one row per housing unit.
--
-- The household half of the PUMS: tenure, rent, mortgage, value, year built, rooms, heating
-- fuel, vehicles, internet access, and the household-level income and composition recodes.
--
--     -- Rent burden by state: the share of renting households paying over 30% of income.
--     SELECT STATE, round(100 * sumIf(WGTP, GRPIP >= 30) / sum(WGTP), 1) AS pct_burdened
--     FROM datasets.acs_pums_household
--     WHERE vintage = 2024 AND period = '1-Year' AND TEN IN ('3') AND HINCP > 0
--     GROUP BY STATE ORDER BY pct_burdened DESC
--
-- WEIGHT WITH WGTP, not PWGTP - this table counts housing units, not people. A vacant unit has
-- no people and still has a row. See acs_pums_person.sql on weighting generally.
--
-- GROUP QUARTERS HAVE NO HOUSEHOLD RECORD WORTH THE NAME. A person in a prison, nursing home or
-- dormitory gets a person record and a placeholder housing record whose SERIALNO contains 'GQ'.
-- Filter on that if a question is about homes rather than about people.
ATTACH TABLE datasets.acs_pums_household UUID '79a18c3e-1d06-566a-998a-e3d204cca541'
(
    vintage UInt16,                             -- the survey year the file is published under
    period LowCardinality(String),              -- '1-Year' or '5-Year'; never mix them, see the README
    -- Two-digit state FIPS, derived: the column was called ST through 2022 and STATE from
    -- 2023, a pure rename with identical codes. Both are kept below as published; this is
    -- the one that is always there, and it is the partition and sort key.
    state LowCardinality(String),
    ACCESS LowCardinality(String),               -- Access to the Internet  [2017 2018 2019 only]
    ACCESSINET LowCardinality(String),           -- Access to the Internet  [2021 2022 2023 2024 5yr only]
    ACR LowCardinality(String),                  -- Lot size
    ADJHSG LowCardinality(String),               -- Adjustment factor for housing dollar amounts (6 implied decimal places)
    ADJINC LowCardinality(String),               -- Adjustment factor for income and earnings dollar amounts (6 implied decimal places)
    AGS LowCardinality(String),                  -- Sales of Agriculture Products (yearly sales, no adjustment factor is applied)
    BATH LowCardinality(String),                 -- Bathtub or shower
    BDSP Nullable(Int32),                        -- Number of bedrooms
    BLD LowCardinality(String),                  -- Units in structure
    BROADBND LowCardinality(String),             -- Cellular data plan for a smartphone or other mobile device
    COMPOTHX LowCardinality(String),             -- Other computer equipment
    CONP Nullable(Int32),                        -- Condo fee (monthly amount, use ADJHSG to adjust CONP to constant dollars)
    CPLT LowCardinality(String),                 -- Couple Type  [2019 2021 2022 2023 2024 5yr only]
    DIALUP LowCardinality(String),               -- Dial-up service
    DIVISION LowCardinality(String),             -- Division code based on 2010 Census definitions
    ELEFP LowCardinality(String),                -- Electricity cost flag variable  [2018 2019 2021 2022 2023 2024 5yr only]
    ELEP Nullable(Int32),                        -- Electricity (monthly cost, use ADJHSG to adjust values 3 and over to constant dollars)
    FACCESSP LowCardinality(String),             -- Access to the Internet allocation flag
    FACRP LowCardinality(String),                -- Lot size allocation flag
    FAGSP LowCardinality(String),                -- Sales of Agricultural Products allocation flag
    FBATHP LowCardinality(String),               -- Bathtub or shower allocation flag
    FBDSP LowCardinality(String),                -- Number of bedrooms allocation flag
    FBLDP LowCardinality(String),                -- Units in structure allocation flag
    FBROADBNDP LowCardinality(String),           -- Cellular data plan for a smartphone or other mobile device allocation flag
    FCOMPOTHXP LowCardinality(String),           -- Other computer equipment allocation flag
    FCONP LowCardinality(String),                -- Condominium fee allocation flag
    FDIALUPP LowCardinality(String),             -- Dial-up service allocation flag
    FELEP LowCardinality(String),                -- Electricity (monthly cost) allocation flag
    FES LowCardinality(String),                  -- Family type and employment status  [2017 2018 2019 only]
    FFINCP LowCardinality(String),               -- Family income (past 12 months) allocation flag
    FFSP LowCardinality(String),                 -- Yearly food stamp/Supplemental Nutrition Assistance Program (SNAP) recipiency allocation fla
    FFULP LowCardinality(String),                -- Fuel cost (yearly cost for fuels other than gas and electricity) allocation flag
    FGASP LowCardinality(String),                -- Gas (monthly cost) allocation flag
    FGRNTP LowCardinality(String),               -- Gross rent (monthly amount) allocation flag
    FHFLP LowCardinality(String),                -- House heating fuel allocation flag
    FHINCP LowCardinality(String),               -- Household income (past 12 months) allocation flag
    FHISPEEDP LowCardinality(String),            -- Broadband (high speed) Internet service such as cable, fiber optic, or DSL service allocatio
    FHOTWATP LowCardinality(String),             -- Water heater allocation flag (Puerto Rico only)
    FINCP Nullable(Int32),                       -- Family income (past 12 months, use ADJINC to adjust FINCP to constant dollars)
    FINSP LowCardinality(String),                -- Fire, hazard, flood insurance (yearly amount) allocation flag
    FKITP LowCardinality(String),                -- Complete kitchen facilities allocation flag
    FLAPTOPP LowCardinality(String),             -- Laptop or desktop allocation flag
    FMHP LowCardinality(String),                 -- Mobile home costs (yearly amount) allocation flag
    FMRGIP LowCardinality(String),               -- First mortgage payment includes fire, hazard, flood insurance allocation flag
    FMRGP LowCardinality(String),                -- First mortgage payment (monthly amount) allocation flag
    FMRGTP LowCardinality(String),               -- First mortgage payment includes real estate taxes allocation flag
    FMRGXP LowCardinality(String),               -- First mortgage status allocation flag
    FMVP LowCardinality(String),                 -- When moved into this house or apartment allocation flag
    FOTHSVCEXP LowCardinality(String),           -- Other Internet service allocation flag
    FPARC LowCardinality(String),                -- Family presence and age of related children
    FPLMP LowCardinality(String),                -- Complete plumbing facilities allocation flag
    FPLMPRP LowCardinality(String),              -- Complete plumbing facilities allocation flag for Puerto Rico
    FREFRP LowCardinality(String),               -- Refrigerator allocation flag
    FRMSP LowCardinality(String),                -- Number of rooms allocation flag
    FRNTMP LowCardinality(String),               -- Meals included in rent allocation flag
    FRNTP LowCardinality(String),                -- Monthly rent allocation flag
    FRWATP LowCardinality(String),               -- Hot and cold running water allocation flag
    FRWATPRP LowCardinality(String),             -- Running water allocation flag for Puerto Rico
    FS LowCardinality(String),                   -- Yearly food stamp/Supplemental Nutrition Assistance Program (SNAP) recipiency
    FSATELLITEP LowCardinality(String),          -- Satellite Internet service allocation flag
    FSINKP LowCardinality(String),               -- Sink with a faucet allocation flag
    FSMARTPHONP LowCardinality(String),          -- Smartphone allocation flag
    FSMOCP LowCardinality(String),               -- Selected monthly owner cost allocation flag
    FSMP LowCardinality(String),                 -- Total payment on second and junior mortgages and home equity loans (monthly amount) allocati
    FSMXHP LowCardinality(String),               -- Home equity loan status allocation flag
    FSMXSP LowCardinality(String),               -- Second mortgage status allocation flag
    FSTOVP LowCardinality(String),               -- Stove or range allocation flag
    FTABLETP LowCardinality(String),             -- Tablet or other portable wireless computer allocation flag
    FTAXP LowCardinality(String),                -- Property taxes (yearly amount) allocation flag
    FTELP LowCardinality(String),                -- Telephone service allocation flag
    FTENP LowCardinality(String),                -- Tenure allocation flag
    FULFP LowCardinality(String),                -- Fuel cost flag variable  [2018 2019 2021 2022 2023 2024 5yr only]
    FULP Nullable(Int32),                        -- Fuel cost (yearly cost for fuels other than gas and electricity, use ADJHSG to adjust values
    FVACDURP LowCardinality(String),             -- Vacancy duration allocation flag  [2021 2022 2023 2024 5yr only]
    FVACOTHP LowCardinality(String),             -- Other vacancy allocation flag  [2021 2022 2023 2024 5yr only]
    FVACSP LowCardinality(String),               -- Vacancy status allocation flag
    FVALP LowCardinality(String),                -- Property value allocation flag
    FVEHP LowCardinality(String),                -- Vehicles available allocation flag
    FWATP LowCardinality(String),                -- Water (yearly cost) allocation flag
    FYBLP LowCardinality(String),                -- When structure first built allocation flag  [2017 2018 2019 only]
    FYRBLTP LowCardinality(String),              -- When structure first built allocation flag  [2021 2022 2023 2024 5yr only]
    GASFP LowCardinality(String),                -- Gas cost flag variable  [2018 2019 2021 2022 2023 2024 5yr only]
    GASP Nullable(Int32),                        -- Gas (monthly cost, use ADJHSG to adjust GASP values 4 and over to constant dollars)
    GRNTP Nullable(Int32),                       -- Gross rent (monthly amount, use ADJHSG to adjust GRNTP to constant dollars)
    GRPIP Nullable(Int32),                       -- Gross rent as a percentage of household income past 12 months
    HFL LowCardinality(String),                  -- House heating fuel
    HHL LowCardinality(String),                  -- Household language
    HHLANP LowCardinality(String),               -- Detailed household language
    HHLDRAGEP Nullable(Int32),                   -- Age of the householder  [2021 2022 2023 2024 5yr only]
    HHLDRHISP LowCardinality(String),            -- Recoded detailed Hispanic origin of the householder  [2021 2022 2023 2024 5yr only]
    HHLDRRAC1P LowCardinality(String),           -- Recoded detailed race code of the householder  [2021 2022 2023 2024 5yr only]
    HHT LowCardinality(String),                  -- Household/family type
    HHT2 LowCardinality(String),                 -- Household/family type (includes cohabiting)  [2019 2021 2022 2023 2024 5yr only]
    HINCP Nullable(Int32),                       -- Household income (past 12 months, use ADJINC to adjust HINCP to constant dollars)
    HISPEED LowCardinality(String),              -- Broadband (high speed) Internet service such as cable, fiber optic, or DSL service
    HOTWAT LowCardinality(String),               -- Water heater (Puerto Rico only)
    HUGCL LowCardinality(String),                -- Household with grandparent living with grandchildren
    HUPAC LowCardinality(String),                -- HH presence and age of children
    HUPAOC LowCardinality(String),               -- HH presence and age of own children
    HUPARC LowCardinality(String),               -- HH presence and age of related children
    INSP Nullable(Int32),                        -- Fire/hazard/flood insurance (yearly amount, use ADJHSG to adjust INSP to constant dollars)
    KIT LowCardinality(String),                  -- Complete kitchen facilities
    LAPTOP LowCardinality(String),               -- Laptop or desktop
    LNGI LowCardinality(String),                 -- Limited English speaking household
    MHP Nullable(Int32),                         -- Mobile home costs (yearly amount, use ADJHSG to adjust MHP to constant dollars)
    MRGI LowCardinality(String),                 -- First mortgage payment includes fire/hazard/flood insurance
    MRGP Nullable(Int32),                        -- First mortgage payment (monthly amount, use ADJHSG to adjust MRGP to constant dollars)
    MRGT LowCardinality(String),                 -- First mortgage payment includes real estate taxes
    MRGX LowCardinality(String),                 -- First mortgage status
    MULTG LowCardinality(String),                -- Multigenerational Household
    MV LowCardinality(String),                   -- When moved into this house or apartment
    NOC Nullable(Int32),                         -- Number of own children in household (unweighted)
    NP Nullable(Int32),                          -- Number of persons in this household
    NPF Nullable(Int32),                         -- Number of persons in family (unweighted)
    NPP LowCardinality(String),                  -- Grandparent headed household with no parent present
    NR LowCardinality(String),                   -- Presence of nonrelative in household
    NRC Nullable(Int32),                         -- Number of related children in household (unweighted)
    OCPIP Nullable(Int32),                       -- Selected monthly owner costs as a percentage of household income during the past 12 months
    OTHSVCEX LowCardinality(String),             -- Other Internet service
    PARTNER LowCardinality(String),              -- Unmarried partner household
    PLM LowCardinality(String),                  -- Complete plumbing facilities
    PLMPRP LowCardinality(String),               -- Complete plumbing facilities for Puerto Rico
    PSF LowCardinality(String),                  -- Presence of subfamilies in Household
    PUMA String,                                 -- Public use microdata area code (PUMA) based on 2010 Census definition (areas with population
    R18 LowCardinality(String),                  -- Presence of persons under 18 years in household (unweighted)
    R60 LowCardinality(String),                  -- Presence of persons 60 years and over in household (unweighted)
    R65 LowCardinality(String),                  -- Presence of persons 65 years and over in household (unweighted)
    REFR LowCardinality(String),                 -- Refrigerator
    REGION LowCardinality(String),               -- Region code based on 2010 Census definitions
    RESMODE LowCardinality(String),              -- Response mode
    RMSP Nullable(Int32),                        -- Number of Rooms
    RNTM LowCardinality(String),                 -- Meals included in rent
    RNTP Nullable(Int32),                        -- Monthly rent (use ADJHSG to adjust RNTP to constant dollars)
    RT LowCardinality(String),                   -- Record Type
    RWAT LowCardinality(String),                 -- Hot and cold running water
    RWATPR LowCardinality(String),               -- Running water
    SATELLITE LowCardinality(String),            -- Satellite Internet service
    SERIALNO String,                             -- Housing unit/GQ person serial number
    SINK LowCardinality(String),                 -- Sink with a faucet
    SMARTPHONE LowCardinality(String),           -- Smartphone
    SMOCP Nullable(Int32),                       -- Selected monthly owner costs (use ADJHSG to adjust SMOCP to constant dollars)
    SMP Nullable(Int32),                         -- Total payment on all second and junior mortgages and home equity loans (monthly amount, use 
    SMX LowCardinality(String),                  -- Second or junior mortgage or home equity loan status
    SRNT LowCardinality(String),                 -- Specified rental unit
    SSMC LowCardinality(String),                 -- Same-sex married couple households  [2017 2018 only]
    ST LowCardinality(String),                   -- State Code based on 2010 Census definitions  [2017 2018 2019 2021 2022 only]
    STATE LowCardinality(String),                -- State code  [2023 2024 5yr only]
    STOV LowCardinality(String),                 -- Stove or range
    SVAL LowCardinality(String),                 -- Specified owner unit
    TABLET LowCardinality(String),               -- Tablet or other portable wireless computer
    TAXAMT Nullable(Int32),                      -- Property taxes (yearly real estate taxes)  [2018 2019 2021 2022 2023 2024 5yr only]
    TAXP LowCardinality(String),                 -- Property taxes (yearly amount, no adjustment factor is applied)  [2017 only]
    TEL LowCardinality(String),                  -- Telephone service
    TEN LowCardinality(String),                  -- Tenure
    TYPE LowCardinality(String),                 -- Type of unit  [2017 2018 2019 only]
    TYPEHUGQ LowCardinality(String),             -- Type of unit  [2021 2022 2023 2024 5yr only]
    VACDUR LowCardinality(String),               -- Vacancy duration  [2021 2022 2023 2024 5yr only]
    VACOTH LowCardinality(String),               -- Other vacancy status  [2021 2022 2023 2024 5yr only]
    VACS LowCardinality(String),                 -- Vacancy status
    VALP Nullable(Int32),                        -- Property value
    VEH LowCardinality(String),                  -- Vehicles (1 ton or less) available
    WATFP LowCardinality(String),                -- Water cost flag variable  [2018 2019 2021 2022 2023 2024 5yr only]
    WATP Nullable(Int32),                        -- Water (yearly cost, use ADJHSG to adjust WATP values 3 and over to constant dollars)
    WGTP UInt32,                                 -- Housing Unit Weight
    WGTP1 Int32,                                 -- Housing Weight replicate 1 (SIGNED: replicate weights can be negative)
    WGTP10 Int32,                                -- Housing Weight replicate 10 (SIGNED: replicate weights can be negative)
    WGTP11 Int32,                                -- Housing Weight replicate 11 (SIGNED: replicate weights can be negative)
    WGTP12 Int32,                                -- Housing Weight replicate 12 (SIGNED: replicate weights can be negative)
    WGTP13 Int32,                                -- Housing Weight replicate 13 (SIGNED: replicate weights can be negative)
    WGTP14 Int32,                                -- Housing Weight replicate 14 (SIGNED: replicate weights can be negative)
    WGTP15 Int32,                                -- Housing Weight replicate 15 (SIGNED: replicate weights can be negative)
    WGTP16 Int32,                                -- Housing Weight replicate 16 (SIGNED: replicate weights can be negative)
    WGTP17 Int32,                                -- Housing Weight replicate 17 (SIGNED: replicate weights can be negative)
    WGTP18 Int32,                                -- Housing Weight replicate 18 (SIGNED: replicate weights can be negative)
    WGTP19 Int32,                                -- Housing Weight replicate 19 (SIGNED: replicate weights can be negative)
    WGTP2 Int32,                                 -- Housing Weight replicate 2 (SIGNED: replicate weights can be negative)
    WGTP20 Int32,                                -- Housing Weight replicate 20 (SIGNED: replicate weights can be negative)
    WGTP21 Int32,                                -- Housing Weight replicate 21 (SIGNED: replicate weights can be negative)
    WGTP22 Int32,                                -- Housing Weight replicate 22 (SIGNED: replicate weights can be negative)
    WGTP23 Int32,                                -- Housing Weight replicate 23 (SIGNED: replicate weights can be negative)
    WGTP24 Int32,                                -- Housing Weight replicate 24 (SIGNED: replicate weights can be negative)
    WGTP25 Int32,                                -- Housing Weight replicate 25 (SIGNED: replicate weights can be negative)
    WGTP26 Int32,                                -- Housing Weight replicate 26 (SIGNED: replicate weights can be negative)
    WGTP27 Int32,                                -- Housing Weight replicate 27 (SIGNED: replicate weights can be negative)
    WGTP28 Int32,                                -- Housing Weight replicate 28 (SIGNED: replicate weights can be negative)
    WGTP29 Int32,                                -- Housing Weight replicate 29 (SIGNED: replicate weights can be negative)
    WGTP3 Int32,                                 -- Housing Weight replicate 3 (SIGNED: replicate weights can be negative)
    WGTP30 Int32,                                -- Housing Weight replicate 30 (SIGNED: replicate weights can be negative)
    WGTP31 Int32,                                -- Housing Weight replicate 31 (SIGNED: replicate weights can be negative)
    WGTP32 Int32,                                -- Housing Weight replicate 32 (SIGNED: replicate weights can be negative)
    WGTP33 Int32,                                -- Housing Weight replicate 33 (SIGNED: replicate weights can be negative)
    WGTP34 Int32,                                -- Housing Weight replicate 34 (SIGNED: replicate weights can be negative)
    WGTP35 Int32,                                -- Housing Weight replicate 35 (SIGNED: replicate weights can be negative)
    WGTP36 Int32,                                -- Housing Weight replicate 36 (SIGNED: replicate weights can be negative)
    WGTP37 Int32,                                -- Housing Weight replicate 37 (SIGNED: replicate weights can be negative)
    WGTP38 Int32,                                -- Housing Weight replicate 38 (SIGNED: replicate weights can be negative)
    WGTP39 Int32,                                -- Housing Weight replicate 39 (SIGNED: replicate weights can be negative)
    WGTP4 Int32,                                 -- Housing Weight replicate 4 (SIGNED: replicate weights can be negative)
    WGTP40 Int32,                                -- Housing Weight replicate 40 (SIGNED: replicate weights can be negative)
    WGTP41 Int32,                                -- Housing Weight replicate 41 (SIGNED: replicate weights can be negative)
    WGTP42 Int32,                                -- Housing Weight replicate 42 (SIGNED: replicate weights can be negative)
    WGTP43 Int32,                                -- Housing Weight replicate 43 (SIGNED: replicate weights can be negative)
    WGTP44 Int32,                                -- Housing Weight replicate 44 (SIGNED: replicate weights can be negative)
    WGTP45 Int32,                                -- Housing Weight replicate 45 (SIGNED: replicate weights can be negative)
    WGTP46 Int32,                                -- Housing Weight replicate 46 (SIGNED: replicate weights can be negative)
    WGTP47 Int32,                                -- Housing Weight replicate 47 (SIGNED: replicate weights can be negative)
    WGTP48 Int32,                                -- Housing Weight replicate 48 (SIGNED: replicate weights can be negative)
    WGTP49 Int32,                                -- Housing Weight replicate 49 (SIGNED: replicate weights can be negative)
    WGTP5 Int32,                                 -- Housing Weight replicate 5 (SIGNED: replicate weights can be negative)
    WGTP50 Int32,                                -- Housing Weight replicate 50 (SIGNED: replicate weights can be negative)
    WGTP51 Int32,                                -- Housing Weight replicate 51 (SIGNED: replicate weights can be negative)
    WGTP52 Int32,                                -- Housing Weight replicate 52 (SIGNED: replicate weights can be negative)
    WGTP53 Int32,                                -- Housing Weight replicate 53 (SIGNED: replicate weights can be negative)
    WGTP54 Int32,                                -- Housing Weight replicate 54 (SIGNED: replicate weights can be negative)
    WGTP55 Int32,                                -- Housing Weight replicate 55 (SIGNED: replicate weights can be negative)
    WGTP56 Int32,                                -- Housing Weight replicate 56 (SIGNED: replicate weights can be negative)
    WGTP57 Int32,                                -- Housing Weight replicate 57 (SIGNED: replicate weights can be negative)
    WGTP58 Int32,                                -- Housing Weight replicate 58 (SIGNED: replicate weights can be negative)
    WGTP59 Int32,                                -- Housing Weight replicate 59 (SIGNED: replicate weights can be negative)
    WGTP6 Int32,                                 -- Housing Weight replicate 6 (SIGNED: replicate weights can be negative)
    WGTP60 Int32,                                -- Housing Weight replicate 60 (SIGNED: replicate weights can be negative)
    WGTP61 Int32,                                -- Housing Weight replicate 61 (SIGNED: replicate weights can be negative)
    WGTP62 Int32,                                -- Housing Weight replicate 62 (SIGNED: replicate weights can be negative)
    WGTP63 Int32,                                -- Housing Weight replicate 63 (SIGNED: replicate weights can be negative)
    WGTP64 Int32,                                -- Housing Weight replicate 64 (SIGNED: replicate weights can be negative)
    WGTP65 Int32,                                -- Housing Weight replicate 65 (SIGNED: replicate weights can be negative)
    WGTP66 Int32,                                -- Housing Weight replicate 66 (SIGNED: replicate weights can be negative)
    WGTP67 Int32,                                -- Housing Weight replicate 67 (SIGNED: replicate weights can be negative)
    WGTP68 Int32,                                -- Housing Weight replicate 68 (SIGNED: replicate weights can be negative)
    WGTP69 Int32,                                -- Housing Weight replicate 69 (SIGNED: replicate weights can be negative)
    WGTP7 Int32,                                 -- Housing Weight replicate 7 (SIGNED: replicate weights can be negative)
    WGTP70 Int32,                                -- Housing Weight replicate 70 (SIGNED: replicate weights can be negative)
    WGTP71 Int32,                                -- Housing Weight replicate 71 (SIGNED: replicate weights can be negative)
    WGTP72 Int32,                                -- Housing Weight replicate 72 (SIGNED: replicate weights can be negative)
    WGTP73 Int32,                                -- Housing Weight replicate 73 (SIGNED: replicate weights can be negative)
    WGTP74 Int32,                                -- Housing Weight replicate 74 (SIGNED: replicate weights can be negative)
    WGTP75 Int32,                                -- Housing Weight replicate 75 (SIGNED: replicate weights can be negative)
    WGTP76 Int32,                                -- Housing Weight replicate 76 (SIGNED: replicate weights can be negative)
    WGTP77 Int32,                                -- Housing Weight replicate 77 (SIGNED: replicate weights can be negative)
    WGTP78 Int32,                                -- Housing Weight replicate 78 (SIGNED: replicate weights can be negative)
    WGTP79 Int32,                                -- Housing Weight replicate 79 (SIGNED: replicate weights can be negative)
    WGTP8 Int32,                                 -- Housing Weight replicate 8 (SIGNED: replicate weights can be negative)
    WGTP80 Int32,                                -- Housing Weight replicate 80 (SIGNED: replicate weights can be negative)
    WGTP9 Int32,                                 -- Housing Weight replicate 9 (SIGNED: replicate weights can be negative)
    WIF LowCardinality(String),                  -- Workers in family during the past 12 months
    WKEXREL LowCardinality(String),              -- Work experience of householder and spouse
    WORKSTAT LowCardinality(String),             -- Work status of householder or spouse in family households
    YBL LowCardinality(String),                  -- When structure first built  [2017 2018 2019 only]
    YRBLT LowCardinality(String)   -- When structure first built  [2021 2022 2023 2024 5yr only]
)
ENGINE = MergeTree
-- No PARTITION BY. Every partition is a separate set of objects to create, merge and delete on a
-- disk that manages a few object operations a second, and parts never merge across a partition
-- boundary - so the column that would have been the partition key goes at the front of the sort
-- key instead, where it prunes just as well and costs nothing.
PARTITION BY tuple()
ORDER BY (vintage, period, state, SERIALNO)
SETTINGS disk = 'acs_pums', refresh_parts_interval = 86400;

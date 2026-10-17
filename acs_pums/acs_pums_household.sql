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
    WGTP1 UInt32,                                -- Housing Weight replicate 1
    WGTP10 UInt32,                               -- Housing Weight replicate 10
    WGTP11 UInt32,                               -- Housing Weight replicate 11
    WGTP12 UInt32,                               -- Housing Weight replicate 12
    WGTP13 UInt32,                               -- Housing Weight replicate 13
    WGTP14 UInt32,                               -- Housing Weight replicate 14
    WGTP15 UInt32,                               -- Housing Weight replicate 15
    WGTP16 UInt32,                               -- Housing Weight replicate 16
    WGTP17 UInt32,                               -- Housing Weight replicate 17
    WGTP18 UInt32,                               -- Housing Weight replicate 18
    WGTP19 UInt32,                               -- Housing Weight replicate 19
    WGTP2 UInt32,                                -- Housing Weight replicate 2
    WGTP20 UInt32,                               -- Housing Weight replicate 20
    WGTP21 UInt32,                               -- Housing Weight replicate 21
    WGTP22 UInt32,                               -- Housing Weight replicate 22
    WGTP23 UInt32,                               -- Housing Weight replicate 23
    WGTP24 UInt32,                               -- Housing Weight replicate 24
    WGTP25 UInt32,                               -- Housing Weight replicate 25
    WGTP26 UInt32,                               -- Housing Weight replicate 26
    WGTP27 UInt32,                               -- Housing Weight replicate 27
    WGTP28 UInt32,                               -- Housing Weight replicate 28
    WGTP29 UInt32,                               -- Housing Weight replicate 29
    WGTP3 UInt32,                                -- Housing Weight replicate 3
    WGTP30 UInt32,                               -- Housing Weight replicate 30
    WGTP31 UInt32,                               -- Housing Weight replicate 31
    WGTP32 UInt32,                               -- Housing Weight replicate 32
    WGTP33 UInt32,                               -- Housing Weight replicate 33
    WGTP34 UInt32,                               -- Housing Weight replicate 34
    WGTP35 UInt32,                               -- Housing Weight replicate 35
    WGTP36 UInt32,                               -- Housing Weight replicate 36
    WGTP37 UInt32,                               -- Housing Weight replicate 37
    WGTP38 UInt32,                               -- Housing Weight replicate 38
    WGTP39 UInt32,                               -- Housing Weight replicate 39
    WGTP4 UInt32,                                -- Housing Weight replicate 4
    WGTP40 UInt32,                               -- Housing Weight replicate 40
    WGTP41 UInt32,                               -- Housing Weight replicate 41
    WGTP42 UInt32,                               -- Housing Weight replicate 42
    WGTP43 UInt32,                               -- Housing Weight replicate 43
    WGTP44 UInt32,                               -- Housing Weight replicate 44
    WGTP45 UInt32,                               -- Housing Weight replicate 45
    WGTP46 UInt32,                               -- Housing Weight replicate 46
    WGTP47 UInt32,                               -- Housing Weight replicate 47
    WGTP48 UInt32,                               -- Housing Weight replicate 48
    WGTP49 UInt32,                               -- Housing Weight replicate 49
    WGTP5 UInt32,                                -- Housing Weight replicate 5
    WGTP50 UInt32,                               -- Housing Weight replicate 50
    WGTP51 UInt32,                               -- Housing Weight replicate 51
    WGTP52 UInt32,                               -- Housing Weight replicate 52
    WGTP53 UInt32,                               -- Housing Weight replicate 53
    WGTP54 UInt32,                               -- Housing Weight replicate 54
    WGTP55 UInt32,                               -- Housing Weight replicate 55
    WGTP56 UInt32,                               -- Housing Weight replicate 56
    WGTP57 UInt32,                               -- Housing Weight replicate 57
    WGTP58 UInt32,                               -- Housing Weight replicate 58
    WGTP59 UInt32,                               -- Housing Weight replicate 59
    WGTP6 UInt32,                                -- Housing Weight replicate 6
    WGTP60 UInt32,                               -- Housing Weight replicate 60
    WGTP61 UInt32,                               -- Housing Weight replicate 61
    WGTP62 UInt32,                               -- Housing Weight replicate 62
    WGTP63 UInt32,                               -- Housing Weight replicate 63
    WGTP64 UInt32,                               -- Housing Weight replicate 64
    WGTP65 UInt32,                               -- Housing Weight replicate 65
    WGTP66 UInt32,                               -- Housing Weight replicate 66
    WGTP67 UInt32,                               -- Housing Weight replicate 67
    WGTP68 UInt32,                               -- Housing Weight replicate 68
    WGTP69 UInt32,                               -- Housing Weight replicate 69
    WGTP7 UInt32,                                -- Housing Weight replicate 7
    WGTP70 UInt32,                               -- Housing Weight replicate 70
    WGTP71 UInt32,                               -- Housing Weight replicate 71
    WGTP72 UInt32,                               -- Housing Weight replicate 72
    WGTP73 UInt32,                               -- Housing Weight replicate 73
    WGTP74 UInt32,                               -- Housing Weight replicate 74
    WGTP75 UInt32,                               -- Housing Weight replicate 75
    WGTP76 UInt32,                               -- Housing Weight replicate 76
    WGTP77 UInt32,                               -- Housing Weight replicate 77
    WGTP78 UInt32,                               -- Housing Weight replicate 78
    WGTP79 UInt32,                               -- Housing Weight replicate 79
    WGTP8 UInt32,                                -- Housing Weight replicate 8
    WGTP80 UInt32,                               -- Housing Weight replicate 80
    WGTP9 UInt32,                                -- Housing Weight replicate 9
    WIF LowCardinality(String),                  -- Workers in family during the past 12 months
    WKEXREL LowCardinality(String),              -- Work experience of householder and spouse
    WORKSTAT LowCardinality(String),             -- Work status of householder or spouse in family households
    YBL LowCardinality(String),                  -- When structure first built  [2017 2018 2019 only]
    YRBLT LowCardinality(String)   -- When structure first built  [2021 2022 2023 2024 5yr only]
)
ENGINE = MergeTree
-- A partition per (vintage, period, state), which is exactly the loader's unit of work: one
-- published zip holds one state of one vintage, so re-loading it is one atomic partition swap.
-- Eight vintages times fifty-two states is a few hundred partitions, which is the right side of
-- the line for object storage.
PARTITION BY (vintage, period, state)
ORDER BY (vintage, period, state, SERIALNO)
SETTINGS disk = 'acs_pums', refresh_parts_interval = 86400;

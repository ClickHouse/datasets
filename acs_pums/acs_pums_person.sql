-- American Community Survey Public Use Microdata Sample: one row per person.
--
-- The ACS asks about 3.5 million addresses a year - roughly one household in forty over five
-- years - and PUMS is the answer sheets, deidentified: age, income, occupation, commute,
-- ancestry, disability, veteran status, language, and a hundred more, one record per person.
-- It is the largest individual-level survey microdata any government publishes for free
-- download, and the thing almost every statistic about Americans is ultimately computed from.
--
--     -- The gender pay gap among full-time workers, by occupation.
--     SELECT SOCP, round(avgIf(WAGP, SEX = '1')) AS men, round(avgIf(WAGP, SEX = '2')) AS women
--     FROM datasets.acs_pums_person
--     WHERE vintage = 2024 AND period = '1-Year' AND WKHP >= 35 AND WAGP > 0
--     GROUP BY SOCP HAVING count() > 500 ORDER BY women / men LIMIT 25
--
-- NOTHING HERE IS A COUNT UNTIL YOU WEIGHT IT. A row is one sampled person standing in for
-- PWGTP real ones; the sample is deliberately not proportional, so an unweighted average over
-- this table is an average over the Census Bureau's sampling design rather than over America.
-- Use sum(PWGTP) where you would count and avgWeighted(x, PWGTP) where you would average. For a
-- standard error, the eighty replicate weights PWGTP1..PWGTP80 are what the Bureau provides.
--
-- PWGTP is unsigned and PWGTP1..PWGTP80 are NOT. Successive-difference replication produces the
-- odd negative weight - Alaska 2017 has three, the lowest -8 - while the main weight, being a
-- count of people, never does. Type them unsigned and the load fails; clamp them at zero and
-- every standard error computed from them is quietly wrong.
--
-- JOIN TO acs_pums_household ON (vintage, period, SERIALNO), which is how a person is attached
-- to where they live. SERIALNO is unique only within a vintage and period.
ATTACH TABLE datasets.acs_pums_person UUID '9ce82b03-96ea-50a9-a7c8-3dabc1d385ef'
(
    vintage UInt16,                             -- the survey year the file is published under
    period LowCardinality(String),              -- '1-Year' or '5-Year'; never mix them, see the README
    -- Two-digit state FIPS, derived: the column was called ST through 2022 and STATE from
    -- 2023, a pure rename with identical codes. Both are kept below as published; this is
    -- the one that is always there, and it is the partition and sort key.
    state LowCardinality(String),
    ADJINC LowCardinality(String),               -- Adjustment factor for income and earnings dollar amounts (6 implied decimal places)
    AGEP Nullable(Int32),                        -- Age
    ANC LowCardinality(String),                  -- Ancestry recode
    ANC1P LowCardinality(String),                -- Recoded Detailed Ancestry - first entry
    ANC2P LowCardinality(String),                -- Recoded Detailed Ancestry - second entry
    CIT LowCardinality(String),                  -- Citizenship status
    CITWP Nullable(Int32),                       -- Year of naturalization write-in
    COW LowCardinality(String),                  -- Class of worker
    DDRS LowCardinality(String),                 -- Self-care difficulty
    DEAR LowCardinality(String),                 -- Hearing difficulty
    DECADE LowCardinality(String),               -- Decade of entry
    DEYE LowCardinality(String),                 -- Vision difficulty
    DIS LowCardinality(String),                  -- Disability recode
    DIVISION LowCardinality(String),             -- Division code based on 2010 Census definitions
    DOUT LowCardinality(String),                 -- Independent living difficulty
    DPHY LowCardinality(String),                 -- Ambulatory difficulty
    DRAT LowCardinality(String),                 -- Veteran service connected disability rating (percentage)
    DRATX LowCardinality(String),                -- Veteran service connected disability rating (checkbox)
    DREM LowCardinality(String),                 -- Cognitive difficulty
    DRIVESP LowCardinality(String),              -- Number of vehicles calculated from JWRI
    ENG LowCardinality(String),                  -- Ability to speak English
    ESP LowCardinality(String),                  -- Employment status of parents
    ESR LowCardinality(String),                  -- Employment status recode
    FAGEP LowCardinality(String),                -- Age allocation flag
    FANCP LowCardinality(String),                -- Ancestry allocation flag
    FCITP LowCardinality(String),                -- Citizenship allocation flag
    FCITWP LowCardinality(String),               -- Year of naturalization write-in allocation flag
    FCOWP LowCardinality(String),                -- Class of worker allocation flag
    FDDRSP LowCardinality(String),               -- Self-care difficulty allocation flag
    FDEARP LowCardinality(String),               -- Hearing difficulty allocation flag
    FDEYEP LowCardinality(String),               -- Vision difficulty allocation flag
    FDISP LowCardinality(String),                -- Disability recode allocation flag
    FDOUTP LowCardinality(String),               -- Independent living difficulty allocation flag
    FDPHYP LowCardinality(String),               -- Ambulatory difficulty allocation flag
    FDRATP LowCardinality(String),               -- Disability rating percentage allocation flag
    FDRATXP LowCardinality(String),              -- Disability rating checkbox allocation flag
    FDREMP LowCardinality(String),               -- Cognitive difficulty allocation flag
    FENGP LowCardinality(String),                -- Ability to speak English allocation flag
    FER LowCardinality(String),                  -- Gave birth to child within the past 12 months
    FESRP LowCardinality(String),                -- Employment status recode allocation flag
    FFERP LowCardinality(String),                -- Gave birth to child within the past 12 months allocation flag
    FFODP LowCardinality(String),                -- Field of Degree allocation flag
    FGCLP LowCardinality(String),                -- Grandparents living with grandchildren allocation flag
    FGCMP LowCardinality(String),                -- Length of time responsible for grandchildren allocation flag
    FGCRP LowCardinality(String),                -- Grandparents responsible for grandchildren allocation flag
    FHICOVP LowCardinality(String),              -- Health insurance coverage recode allocation flag
    FHIMRKSP LowCardinality(String),             -- Subsidized Marketplace Coverage allocation flag  [2019 2021 2022 2023 2024 only]
    FHINS1P LowCardinality(String),              -- Insurance through a current or former employer or union allocation flag
    FHINS2P LowCardinality(String),              -- Insurance purchased directly from an insurance company allocation flag
    FHINS3C LowCardinality(String),              -- Medicare coverage given through the eligibility coverage edit
    FHINS3P LowCardinality(String),              -- Medicare, for people 65 or older, or people with certain disabilities allocation flag
    FHINS4C LowCardinality(String),              -- Medicaid coverage given through the eligibility coverage edit
    FHINS4P LowCardinality(String),              -- Medicaid, medical assistance, or any kind of government-assistance plan for people with low 
    FHINS5C LowCardinality(String),              -- TRICARE coverage given through the eligibility coverage edit
    FHINS5P LowCardinality(String),              -- TRICARE or other military health care allocation flag
    FHINS6P LowCardinality(String),              -- VA (including those who have ever used or enrolled for VA health care) allocation flag
    FHINS7P LowCardinality(String),              -- Indian health service allocation flag
    FHISP LowCardinality(String),                -- Detailed Hispanic origin allocation flag
    FINDP LowCardinality(String),                -- Industry allocation flag
    FINTP LowCardinality(String),                -- Interest, dividend, and net rental income allocation flag
    FJWDP LowCardinality(String),                -- Time of departure to work allocation flag
    FJWMNP LowCardinality(String),               -- Travel time to work allocation flag
    FJWRIP LowCardinality(String),               -- Vehicle occupancy allocation flag
    FJWTRNSP LowCardinality(String),             -- Means of transportation to work allocation flag  [2019 2021 2022 2023 2024 5yr only]
    FJWTRP LowCardinality(String),               -- Means of transportation to work allocation flag  [2017 2018 only]
    FLANP LowCardinality(String),                -- Language spoken at home allocation flag
    FLANXP LowCardinality(String),               -- Language other than English allocation flag
    FMARHDP LowCardinality(String),              -- Divorced in the past 12 months allocation flag
    FMARHMP LowCardinality(String),              -- Married in the past 12 months allocation flag
    FMARHTP LowCardinality(String),              -- Times married allocation flag
    FMARHWP LowCardinality(String),              -- Widowed in the past 12 months allocation flag
    FMARHYP LowCardinality(String),              -- Year last married allocation flag
    FMARP LowCardinality(String),                -- Marital status allocation flag
    FMIGP LowCardinality(String),                -- Mobility status allocation flag
    FMIGSP LowCardinality(String),               -- Migration state allocation flag
    FMILPP LowCardinality(String),               -- Military periods of service allocation flag
    FMILSP LowCardinality(String),               -- Military service allocation flag
    FOCCP LowCardinality(String),                -- Occupation allocation flag
    FOD1P LowCardinality(String),                -- Recoded field of degree - first entry
    FOD2P LowCardinality(String),                -- Recoded field of degree - second entry
    FOIP LowCardinality(String),                 -- All other income allocation flag
    FPAP LowCardinality(String),                 -- Public assistance income allocation flag
    FPERNP LowCardinality(String),               -- Total person's earnings allocation flag
    FPINCP LowCardinality(String),               -- Total person's income (signed) allocation flag
    FPOBP LowCardinality(String),                -- Place of birth allocation flag
    FPOWSP LowCardinality(String),               -- Place of work state allocation flag
    FPRIVCOVP LowCardinality(String),            -- Private health insurance coverage recode allocation flag
    FPUBCOVP LowCardinality(String),             -- Public health coverage recode allocation flag
    FRACP LowCardinality(String),                -- Detailed race allocation flag
    FRELP LowCardinality(String),                -- Relationship allocation flag  [2017 2018 only]
    FRELSHIPP LowCardinality(String),            -- Relationship allocation flag  [2019 2021 2022 2023 2024 5yr only]
    FRETP LowCardinality(String),                -- Retirement income allocation flag
    FSCHGP LowCardinality(String),               -- Grade attending allocation flag
    FSCHLP LowCardinality(String),               -- Highest education allocation flag
    FSCHP LowCardinality(String),                -- School enrollment allocation flag
    FSEMP LowCardinality(String),                -- Self-employment income allocation flag
    FSEXP LowCardinality(String),                -- Sex allocation flag
    FSSIP LowCardinality(String),                -- Supplementary Security Income allocation flag
    FSSP LowCardinality(String),                 -- Social Security income allocation flag
    FWAGP LowCardinality(String),                -- Wages and salary income allocation flag
    FWKHP LowCardinality(String),                -- Usual hours worked per week past 12 months allocation flag
    FWKLP LowCardinality(String),                -- Last worked allocation flag
    FWKWNP LowCardinality(String),               -- Weeks worked past 12 months allocation flag  [2019 2021 2022 2023 2024 5yr only]
    FWKWP LowCardinality(String),                -- Weeks worked past 12 months allocation flag  [2017 2018 only]
    FWRKP LowCardinality(String),                -- Worked last week allocation flag
    FYOEP LowCardinality(String),                -- Year of entry allocation flag
    GCL LowCardinality(String),                  -- Grandparents living with grandchildren
    GCM LowCardinality(String),                  -- Length of time responsible for grandchildren
    GCR LowCardinality(String),                  -- Grandparents responsible for grandchildren
    HICOV LowCardinality(String),                -- Health insurance coverage recode
    HIMRKS LowCardinality(String),               -- Subsidized Marketplace Coverage  [2019 2021 2022 2023 2024 only]
    HINS1 LowCardinality(String),                -- Insurance through a current or former employer or union
    HINS2 LowCardinality(String),                -- Insurance purchased directly from an insurance company
    HINS3 LowCardinality(String),                -- Medicare, for people 65 and older, or people with certain disabilities
    HINS4 LowCardinality(String),                -- Medicaid, Medical Assistance, or any kind of government-assistance plan for those with low i
    HINS5 LowCardinality(String),                -- TRICARE or other military health care
    HINS6 LowCardinality(String),                -- VA (including those who have ever used or enrolled for VA health care)
    HINS7 LowCardinality(String),                -- Indian Health Service
    HISP LowCardinality(String),                 -- Recoded detailed Hispanic origin
    INDP LowCardinality(String),                 -- Industry recode for 2013 and later based on 2012 IND codes
    INTP Nullable(Int32),                        -- Interest, dividends, and net rental income past 12 months (signed, use ADJINC to adjust to c
    JWAP LowCardinality(String),                 -- Time of arrival at work - hour and minute
    JWDP LowCardinality(String),                 -- Time of departure for work - hour and minute
    JWMNP Nullable(Int32),                       -- Travel time to work
    JWRIP Nullable(Int32),                       -- Vehicle occupancy
    JWTR LowCardinality(String),                 -- Means of transportation to work  [2017 2018 only]
    JWTRNS LowCardinality(String),               -- Means of transportation to work  [2019 2021 2022 2023 2024 5yr only]
    LANP LowCardinality(String),                 -- Language spoken at home
    LANX LowCardinality(String),                 -- Language other than English spoken at home
    MAR LowCardinality(String),                  -- Marital status
    MARHD LowCardinality(String),                -- Divorced in the past 12 months
    MARHM LowCardinality(String),                -- Married in the past 12 months
    MARHT LowCardinality(String),                -- Number of times married
    MARHW LowCardinality(String),                -- Widowed in the past 12 months
    MARHYP Nullable(Int32),                      -- Year last married
    MIG LowCardinality(String),                  -- Mobility status (lived here 1 year ago)
    MIGPUMA LowCardinality(String),              -- Migration PUMA based on 2010 Census definition
    MIGSP LowCardinality(String),                -- Migration recode - State or foreign country code
    MIL LowCardinality(String),                  -- Military service
    MLPA LowCardinality(String),                 -- Served September 2001 or later
    MLPB LowCardinality(String),                 -- Served August 1990 - August 2001 (including Persian Gulf War)
    MLPCD LowCardinality(String),                -- Served May 1975 - July 1990
    MLPE LowCardinality(String),                 -- Served Vietnam era (August 1964 - April 1975)
    MLPFG LowCardinality(String),                -- Served February 1955 - July 1964
    MLPH LowCardinality(String),                 -- Served Korean War (July 1950 - January 1955)  [2017 2018 2019 2021 2022 2023 only]
    MLPHJ LowCardinality(String),                -- Wartime service between December 1941 and January 1955 (including the Korean War and World W  [2024 5yr only]
    MLPI LowCardinality(String),                 -- Served January 1947 - June 1950  [2017 2018 2019 only]
    MLPIK LowCardinality(String),                -- Peacetime service before June 1950 (Prior to 2024, Peacetime service before July 1950)  [2021 2022 2023 2024 5yr only]
    MLPJ LowCardinality(String),                 -- Served World War II (December 1941 - December 1946)  [2017 2018 2019 2021 2022 2023 only]
    MLPK LowCardinality(String),                 -- Served November 1941 or earlier  [2017 2018 2019 only]
    MSP LowCardinality(String),                  -- Married, spouse present/spouse absent
    NAICSP LowCardinality(String),               -- NAICS Industry recode for 2013 and later based on 2012 NAICS codes
    NATIVITY LowCardinality(String),             -- Nativity
    NOP LowCardinality(String),                  -- Nativity of parent
    NWAB LowCardinality(String),                 -- Temporary absence from work (UNEDITED - See 'Employment Status Recode' (ESR))
    NWAV LowCardinality(String),                 -- Available for work (UNEDITED - See 'Employment Status Recode' (ESR))
    NWLA LowCardinality(String),                 -- On layoff from work (UNEDITED - See 'Employment Status Recode' (ESR))
    NWLK LowCardinality(String),                 -- Looking for work (UNEDITED - See 'Employment Status Recode' (ESR))
    NWRE LowCardinality(String),                 -- Informed of recall (UNEDITED - See 'Employment Status Recode' (ESR))
    OC LowCardinality(String),                   -- Own child
    OCCP LowCardinality(String),                 -- Occupation recode for 2012 and later based on 2010 OCC codes
    OIP Nullable(Int32),                         -- All other income past 12 months (use ADJINC to adjust to constant dollars)
    PAOC LowCardinality(String),                 -- Presence and age of own children
    PAP Nullable(Int32),                         -- Public assistance income past 12 months (use ADJINC to adjust to constant dollars)
    PERNP Nullable(Int32),                       -- Total person's earnings (use ADJINC to adjust to constant dollars)
    PINCP Nullable(Int32),                       -- Total person's income (signed, use ADJINC to adjust to constant dollars)
    POBP LowCardinality(String),                 -- Place of birth (Recode)
    POVPIP Nullable(Int32),                      -- Income-to-poverty ratio recode
    POWPUMA LowCardinality(String),              -- Place of work PUMA based on 2010 Census definition
    POWSP LowCardinality(String),                -- Place of work - State or foreign country recode
    PRIVCOV LowCardinality(String),              -- Private health insurance coverage recode
    PUBCOV LowCardinality(String),               -- Public health coverage recode
    PUMA String,                                 -- Public use microdata area code (PUMA) based on 2010 Census definition (areas with population
    PWGTP UInt32,                                -- Person's weight
    PWGTP1 Int32,                                -- Person's Weight replicate 1 (SIGNED: replicate weights can be negative)
    PWGTP10 Int32,                               -- Person's Weight replicate 10 (SIGNED: replicate weights can be negative)
    PWGTP11 Int32,                               -- Person's Weight replicate 11 (SIGNED: replicate weights can be negative)
    PWGTP12 Int32,                               -- Person's Weight replicate 12 (SIGNED: replicate weights can be negative)
    PWGTP13 Int32,                               -- Person's Weight replicate 13 (SIGNED: replicate weights can be negative)
    PWGTP14 Int32,                               -- Person's Weight replicate 14 (SIGNED: replicate weights can be negative)
    PWGTP15 Int32,                               -- Person's Weight replicate 15 (SIGNED: replicate weights can be negative)
    PWGTP16 Int32,                               -- Person's Weight replicate 16 (SIGNED: replicate weights can be negative)
    PWGTP17 Int32,                               -- Person's Weight replicate 17 (SIGNED: replicate weights can be negative)
    PWGTP18 Int32,                               -- Person's Weight replicate 18 (SIGNED: replicate weights can be negative)
    PWGTP19 Int32,                               -- Person's Weight replicate 19 (SIGNED: replicate weights can be negative)
    PWGTP2 Int32,                                -- Person's Weight replicate 2 (SIGNED: replicate weights can be negative)
    PWGTP20 Int32,                               -- Person's Weight replicate 20 (SIGNED: replicate weights can be negative)
    PWGTP21 Int32,                               -- Person's Weight replicate 21 (SIGNED: replicate weights can be negative)
    PWGTP22 Int32,                               -- Person's Weight replicate 22 (SIGNED: replicate weights can be negative)
    PWGTP23 Int32,                               -- Person's Weight replicate 23 (SIGNED: replicate weights can be negative)
    PWGTP24 Int32,                               -- Person's Weight replicate 24 (SIGNED: replicate weights can be negative)
    PWGTP25 Int32,                               -- Person's Weight replicate 25 (SIGNED: replicate weights can be negative)
    PWGTP26 Int32,                               -- Person's Weight replicate 26 (SIGNED: replicate weights can be negative)
    PWGTP27 Int32,                               -- Person's Weight replicate 27 (SIGNED: replicate weights can be negative)
    PWGTP28 Int32,                               -- Person's Weight replicate 28 (SIGNED: replicate weights can be negative)
    PWGTP29 Int32,                               -- Person's Weight replicate 29 (SIGNED: replicate weights can be negative)
    PWGTP3 Int32,                                -- Person's Weight replicate 3 (SIGNED: replicate weights can be negative)
    PWGTP30 Int32,                               -- Person's Weight replicate 30 (SIGNED: replicate weights can be negative)
    PWGTP31 Int32,                               -- Person's Weight replicate 31 (SIGNED: replicate weights can be negative)
    PWGTP32 Int32,                               -- Person's Weight replicate 32 (SIGNED: replicate weights can be negative)
    PWGTP33 Int32,                               -- Person's Weight replicate 33 (SIGNED: replicate weights can be negative)
    PWGTP34 Int32,                               -- Person's Weight replicate 34 (SIGNED: replicate weights can be negative)
    PWGTP35 Int32,                               -- Person's Weight replicate 35 (SIGNED: replicate weights can be negative)
    PWGTP36 Int32,                               -- Person's Weight replicate 36 (SIGNED: replicate weights can be negative)
    PWGTP37 Int32,                               -- Person's Weight replicate 37 (SIGNED: replicate weights can be negative)
    PWGTP38 Int32,                               -- Person's Weight replicate 38 (SIGNED: replicate weights can be negative)
    PWGTP39 Int32,                               -- Person's Weight replicate 39 (SIGNED: replicate weights can be negative)
    PWGTP4 Int32,                                -- Person's Weight replicate 4 (SIGNED: replicate weights can be negative)
    PWGTP40 Int32,                               -- Person's Weight replicate 40 (SIGNED: replicate weights can be negative)
    PWGTP41 Int32,                               -- Person's Weight replicate 41 (SIGNED: replicate weights can be negative)
    PWGTP42 Int32,                               -- Person's Weight replicate 42 (SIGNED: replicate weights can be negative)
    PWGTP43 Int32,                               -- Person's Weight replicate 43 (SIGNED: replicate weights can be negative)
    PWGTP44 Int32,                               -- Person's Weight replicate 44 (SIGNED: replicate weights can be negative)
    PWGTP45 Int32,                               -- Person's Weight replicate 45 (SIGNED: replicate weights can be negative)
    PWGTP46 Int32,                               -- Person's Weight replicate 46 (SIGNED: replicate weights can be negative)
    PWGTP47 Int32,                               -- Person's Weight replicate 47 (SIGNED: replicate weights can be negative)
    PWGTP48 Int32,                               -- Person's Weight replicate 48 (SIGNED: replicate weights can be negative)
    PWGTP49 Int32,                               -- Person's Weight replicate 49 (SIGNED: replicate weights can be negative)
    PWGTP5 Int32,                                -- Person's Weight replicate 5 (SIGNED: replicate weights can be negative)
    PWGTP50 Int32,                               -- Person's Weight replicate 50 (SIGNED: replicate weights can be negative)
    PWGTP51 Int32,                               -- Person's Weight replicate 51 (SIGNED: replicate weights can be negative)
    PWGTP52 Int32,                               -- Person's Weight replicate 52 (SIGNED: replicate weights can be negative)
    PWGTP53 Int32,                               -- Person's Weight replicate 53 (SIGNED: replicate weights can be negative)
    PWGTP54 Int32,                               -- Person's Weight replicate 54 (SIGNED: replicate weights can be negative)
    PWGTP55 Int32,                               -- Person's Weight replicate 55 (SIGNED: replicate weights can be negative)
    PWGTP56 Int32,                               -- Person's Weight replicate 56 (SIGNED: replicate weights can be negative)
    PWGTP57 Int32,                               -- Person's Weight replicate 57 (SIGNED: replicate weights can be negative)
    PWGTP58 Int32,                               -- Person's Weight replicate 58 (SIGNED: replicate weights can be negative)
    PWGTP59 Int32,                               -- Person's Weight replicate 59 (SIGNED: replicate weights can be negative)
    PWGTP6 Int32,                                -- Person's Weight replicate 6 (SIGNED: replicate weights can be negative)
    PWGTP60 Int32,                               -- Person's Weight replicate 60 (SIGNED: replicate weights can be negative)
    PWGTP61 Int32,                               -- Person's Weight replicate 61 (SIGNED: replicate weights can be negative)
    PWGTP62 Int32,                               -- Person's Weight replicate 62 (SIGNED: replicate weights can be negative)
    PWGTP63 Int32,                               -- Person's Weight replicate 63 (SIGNED: replicate weights can be negative)
    PWGTP64 Int32,                               -- Person's Weight replicate 64 (SIGNED: replicate weights can be negative)
    PWGTP65 Int32,                               -- Person's Weight replicate 65 (SIGNED: replicate weights can be negative)
    PWGTP66 Int32,                               -- Person's Weight replicate 66 (SIGNED: replicate weights can be negative)
    PWGTP67 Int32,                               -- Person's Weight replicate 67 (SIGNED: replicate weights can be negative)
    PWGTP68 Int32,                               -- Person's Weight replicate 68 (SIGNED: replicate weights can be negative)
    PWGTP69 Int32,                               -- Person's Weight replicate 69 (SIGNED: replicate weights can be negative)
    PWGTP7 Int32,                                -- Person's Weight replicate 7 (SIGNED: replicate weights can be negative)
    PWGTP70 Int32,                               -- Person's Weight replicate 70 (SIGNED: replicate weights can be negative)
    PWGTP71 Int32,                               -- Person's Weight replicate 71 (SIGNED: replicate weights can be negative)
    PWGTP72 Int32,                               -- Person's Weight replicate 72 (SIGNED: replicate weights can be negative)
    PWGTP73 Int32,                               -- Person's Weight replicate 73 (SIGNED: replicate weights can be negative)
    PWGTP74 Int32,                               -- Person's Weight replicate 74 (SIGNED: replicate weights can be negative)
    PWGTP75 Int32,                               -- Person's Weight replicate 75 (SIGNED: replicate weights can be negative)
    PWGTP76 Int32,                               -- Person's Weight replicate 76 (SIGNED: replicate weights can be negative)
    PWGTP77 Int32,                               -- Person's Weight replicate 77 (SIGNED: replicate weights can be negative)
    PWGTP78 Int32,                               -- Person's Weight replicate 78 (SIGNED: replicate weights can be negative)
    PWGTP79 Int32,                               -- Person's Weight replicate 79 (SIGNED: replicate weights can be negative)
    PWGTP8 Int32,                                -- Person's Weight replicate 8 (SIGNED: replicate weights can be negative)
    PWGTP80 Int32,                               -- Person's Weight replicate 80 (SIGNED: replicate weights can be negative)
    PWGTP9 Int32,                                -- Person's Weight replicate 9 (SIGNED: replicate weights can be negative)
    QTRBIR LowCardinality(String),               -- Quarter of birth
    RAC1P LowCardinality(String),                -- Recoded detailed race code
    RAC2P LowCardinality(String),                -- Recoded detailed race code  [2017 2018 2019 2021 2022 2023 2024 only]
    RAC2P19 LowCardinality(String),              -- Recoded detailed race code for data years prior to 2023  [5yr only]
    RAC2P24 LowCardinality(String),              -- Recoded detailed race code for data year 2024  [5yr only]
    RAC3P LowCardinality(String),                -- Recoded detailed race code
    RACAIAN LowCardinality(String),              -- American Indian and Alaska Native recode (American Indian and Alaska Native alone or in comb
    RACASN LowCardinality(String),               -- Asian recode (Asian alone or in combination with one or more other races)
    RACBLK LowCardinality(String),               -- Black or African American recode (Black alone or in combination with one or more other races
    RACNH LowCardinality(String),                -- Native Hawaiian recode (Native Hawaiian alone or in combination with one or more other races
    RACNUM String,                               -- Number of major race groups represented
    RACPI LowCardinality(String),                -- Other Pacific Islander recode (Other Pacific Islander alone or in combination with one or mo
    RACSOR LowCardinality(String),               -- Some other race recode (Some other race alone or in combination with one or more other races
    RACWHT LowCardinality(String),               -- White recode (White alone or in combination with one or more other races)
    RC LowCardinality(String),                   -- Related child
    REGION LowCardinality(String),               -- Region code based on 2010 Census definitions
    RELP LowCardinality(String),                 -- Relationship  [2017 2018 only]
    RELSHIPP LowCardinality(String),             -- Relationship  [2019 2021 2022 2023 2024 5yr only]
    RETP Nullable(Int32),                        -- Retirement income past 12 months (use ADJINC to adjust to constant dollars)
    RT LowCardinality(String),                   -- Record Type
    SCH LowCardinality(String),                  -- School enrollment
    SCHG LowCardinality(String),                 -- Grade level attending
    SCHL LowCardinality(String),                 -- Educational attainment
    SCIENGP LowCardinality(String),              -- Field of Degree Science and Engineering Flag - NSF Definition
    SCIENGRLP LowCardinality(String),            -- Field of Degree Science and Engineering Related Flag - NSF Definition
    SEMP Nullable(Int32),                        -- Self-employment income past 12 months (signed, use ADJINC to adjust SEMP to constant dollars
    SERIALNO String,                             -- Housing unit/GQ person serial number
    SEX LowCardinality(String),                  -- Sex
    SFN LowCardinality(String),                  -- Subfamily number
    SFR LowCardinality(String),                  -- Subfamily relationship
    SOCP LowCardinality(String),                 -- SOC Occupation code for 2012 and later based on 2010 SOC codes
    SPORDER String,                              -- Person number
    SSIP Nullable(Int32),                        -- Supplementary Security Income past 12 months (use ADJINC to adjust SSIP to constant dollars)
    SSP Nullable(Int32),                         -- Social Security income past 12 months (use ADJINC to adjust SSP to constant dollars)
    ST LowCardinality(String),                   -- State Code based on 2010 Census definitions  [2017 2018 2019 2021 2022 only]
    STATE LowCardinality(String),                -- State code  [2023 2024 5yr only]
    VPS LowCardinality(String),                  -- Veteran period of service  [2017 2018 2019 2021 2022 2023 only]
    VPSP LowCardinality(String),                 -- Veteran period of service (prior to 2024, Vietnam War was referred to as Vietnam era)  [2024 5yr only]
    WAGP Nullable(Int32),                        -- Wages or salary income past 12 months (use ADJINC to adjust WAGP to constant dollars)
    WAOB LowCardinality(String),                 -- World area of birth
    WKHP Nullable(Int32),                        -- Usual hours worked per week past 12 months
    WKL LowCardinality(String),                  -- When last worked
    WKW LowCardinality(String),                  -- Weeks worked during past 12 months  [2017 2018 only]
    WKWN Nullable(Int32),                        -- Weeks worked during past 12 months  [2019 2021 2022 2023 2024 5yr only]
    WRK LowCardinality(String),                  -- Worked last week
    YOEP Nullable(Int32)   -- Year of entry
)
ENGINE = MergeTree
-- No PARTITION BY. Every partition is a separate set of objects to create, merge and delete on a
-- disk that manages a few object operations a second, and parts never merge across a partition
-- boundary - so the column that would have been the partition key goes at the front of the sort
-- key instead, where it prunes just as well and costs nothing.
PARTITION BY tuple()
ORDER BY (vintage, period, state, SERIALNO)
SETTINGS disk = 'acs_pums', refresh_parts_interval = 86400;

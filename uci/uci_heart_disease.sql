-- Heart Disease (Janosi, Steinbrunn, Pfisterer and Detrano, 1988): 920 patients referred for
-- coronary angiography at four clinics, the fourteen attributes every published experiment uses,
-- and the angiographic diagnosis.
--
--     SELECT site, count(), round(avg(num > 0), 2) AS diseased, countIf(isNull(chol)) AS no_chol
--     FROM datasets.uci_heart_disease GROUP BY site
--
-- Four files, one per site: Cleveland Clinic (303), the Hungarian Institute of Cardiology in
-- Budapest (294), University Hospitals of Zurich and Basel (123) and the Long Beach VA Medical
-- Center (200). Almost every paper uses only Cleveland - the others are mostly missing values:
-- ca is absent for 607 of the 617 patients outside it, thal for 484. '?' in the source is NULL
-- here. A missing cholesterol is also written as 0 - for all 123 Swiss patients and 49 at the VA
-- - and that is kept as the source has it, so filter `chol > 0` rather than `isNotNull(chol)`.
--
-- num is the diagnosis: 0 for less than 50% narrowing of any major vessel, 1 to 4 otherwise.
-- Most experiments only distinguish 0 from the rest.
ATTACH TABLE datasets.uci_heart_disease UUID 'ba15f2ff-8e20-548a-bfd0-11f4968cdbc1'
(
    site LowCardinality(String) COMMENT 'cleveland, hungarian, switzerland or va - which processed.<site>.data the row is from',
    row UInt16 COMMENT 'Line number in the file, from 1',
    age Nullable(Float32) COMMENT 'years',
    sex Nullable(Float32) COMMENT '1 male, 0 female',
    cp Nullable(Float32) COMMENT 'Chest pain: 1 typical angina, 2 atypical, 3 non-anginal, 4 asymptomatic',
    trestbps Nullable(Float32) COMMENT 'Resting blood pressure on admission, mm Hg',
    chol Nullable(Float32) COMMENT 'Serum cholesterol, mg/dl',
    fbs Nullable(Float32) COMMENT 'Fasting blood sugar > 120 mg/dl: 1 true, 0 false',
    restecg Nullable(Float32) COMMENT 'Resting ECG: 0 normal, 1 ST-T abnormality, 2 left ventricular hypertrophy',
    thalach Nullable(Float32) COMMENT 'Maximum heart rate achieved',
    exang Nullable(Float32) COMMENT 'Exercise-induced angina: 1 yes, 0 no',
    oldpeak Nullable(Float32) COMMENT 'ST depression induced by exercise relative to rest',
    slope Nullable(Float32) COMMENT 'Slope of the peak exercise ST segment: 1 up, 2 flat, 3 down',
    ca Nullable(Float32) COMMENT 'Major vessels coloured by fluoroscopy, 0 to 3',
    thal Nullable(Float32) COMMENT '3 normal, 6 fixed defect, 7 reversible defect',
    num UInt8 COMMENT 'Diagnosis: 0 no disease, 1 to 4 disease'
)
ENGINE = MergeTree
ORDER BY (site, row)
SETTINGS disk = 'datasets', refresh_parts_interval = 43200;

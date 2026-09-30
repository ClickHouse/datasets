-- Backblaze Drive Stats: one row per hard drive per day, for every drive in Backblaze's data
-- centres since 2013. What model it is, how long it has been spinning, every SMART attribute it
-- reports, and - on exactly one day of its life - whether it failed.
--
-- This is the largest public record of how storage hardware actually dies. The `failure` column is
-- the point: it is 1 on the last day a drive was in service before being removed for failure, and 0
-- on every other day, so an annualised failure rate per model is a sum and a count away.
--
-- The schema grew over thirteen years - `datacenter` and `cluster_id` arrive in 2023, `vault_id` in
-- 2021, and the set of SMART attributes changes almost every quarter. These are all 197 columns
-- Backblaze has ever published, and the loader matches each daily file by column name, so a file
-- that lacks a column leaves it null rather than shifting everything after it.
ATTACH TABLE datasets.backblaze_drive_stats UUID 'e23bd401-a4b1-5741-8d41-ae974ebd3f06'
(
    date                 Date CODEC(Delta, ZSTD(3)),            -- the day this snapshot was taken
    serial_number        String CODEC(ZSTD(3)),                 -- the drive's serial number - its identity across its whole life
    model                LowCardinality(String),                -- manufacturer model string, as the drive reports it
    capacity_bytes       Int64 CODEC(T64, ZSTD(3)),             -- reported capacity; -1 where the drive did not report one
    failure              UInt8 CODEC(ZSTD(3)),                  -- 1 on the last day a drive was in service before being replaced for failure
    datacenter           LowCardinality(Nullable(String)),      -- recorded from 2023 Q2; null before that
    cluster_id           Nullable(Int32) CODEC(T64, ZSTD(3)),   -- recorded from 2023 Q2
    vault_id             Nullable(Int32) CODEC(T64, ZSTD(3)),   -- the vault the drive belongs to; from 2021 Q3
    pod_id               Nullable(Int16) CODEC(T64, ZSTD(3)),   -- the storage pod within the vault
    pod_slot_num         Nullable(Int16) CODEC(T64, ZSTD(3)),   -- the physical slot in the pod; -1 where unknown
    is_legacy_format     Nullable(Bool),                        -- whether the row came from the pre-vault schema
    smart_1_normalized   Nullable(Int16) CODEC(T64, ZSTD(3)),   -- SMART 1, vendor-normalised (higher is healthier)
    smart_1_raw          Nullable(Int64) CODEC(Delta, ZSTD(3)), -- SMART 1, raw counter as the drive reports it
    smart_2_normalized   Nullable(Int16) CODEC(T64, ZSTD(3)),   -- SMART 2, vendor-normalised (higher is healthier)
    smart_2_raw          Nullable(Int64) CODEC(Delta, ZSTD(3)), -- SMART 2, raw counter as the drive reports it
    smart_3_normalized   Nullable(Int16) CODEC(T64, ZSTD(3)),   -- SMART 3, vendor-normalised (higher is healthier)
    smart_3_raw          Nullable(Int64) CODEC(Delta, ZSTD(3)), -- SMART 3, raw counter as the drive reports it
    smart_4_normalized   Nullable(Int16) CODEC(T64, ZSTD(3)),   -- SMART 4, vendor-normalised (higher is healthier)
    smart_4_raw          Nullable(Int64) CODEC(Delta, ZSTD(3)), -- SMART 4, raw counter as the drive reports it
    smart_5_normalized   Nullable(Int16) CODEC(T64, ZSTD(3)),   -- SMART 5, vendor-normalised (higher is healthier)
    smart_5_raw          Nullable(Int64) CODEC(Delta, ZSTD(3)), -- SMART 5, raw counter as the drive reports it
    smart_7_normalized   Nullable(Int16) CODEC(T64, ZSTD(3)),   -- SMART 7, vendor-normalised (higher is healthier)
    smart_7_raw          Nullable(Int64) CODEC(Delta, ZSTD(3)), -- SMART 7, raw counter as the drive reports it
    smart_8_normalized   Nullable(Int16) CODEC(T64, ZSTD(3)),   -- SMART 8, vendor-normalised (higher is healthier)
    smart_8_raw          Nullable(Int64) CODEC(Delta, ZSTD(3)), -- SMART 8, raw counter as the drive reports it
    smart_9_normalized   Nullable(Int16) CODEC(T64, ZSTD(3)),   -- SMART 9, vendor-normalised (higher is healthier)
    smart_9_raw          Nullable(Int64) CODEC(Delta, ZSTD(3)), -- SMART 9, raw counter as the drive reports it
    smart_10_normalized  Nullable(Int16) CODEC(T64, ZSTD(3)),   -- SMART 10, vendor-normalised (higher is healthier)
    smart_10_raw         Nullable(Int64) CODEC(Delta, ZSTD(3)), -- SMART 10, raw counter as the drive reports it
    smart_11_normalized  Nullable(Int16) CODEC(T64, ZSTD(3)),   -- SMART 11, vendor-normalised (higher is healthier)
    smart_11_raw         Nullable(Int64) CODEC(Delta, ZSTD(3)), -- SMART 11, raw counter as the drive reports it
    smart_12_normalized  Nullable(Int16) CODEC(T64, ZSTD(3)),   -- SMART 12, vendor-normalised (higher is healthier)
    smart_12_raw         Nullable(Int64) CODEC(Delta, ZSTD(3)), -- SMART 12, raw counter as the drive reports it
    smart_13_normalized  Nullable(Int16) CODEC(T64, ZSTD(3)),   -- SMART 13, vendor-normalised (higher is healthier)
    smart_13_raw         Nullable(Int64) CODEC(Delta, ZSTD(3)), -- SMART 13, raw counter as the drive reports it
    smart_15_normalized  Nullable(Int16) CODEC(T64, ZSTD(3)),   -- SMART 15, vendor-normalised (higher is healthier)
    smart_15_raw         Nullable(Int64) CODEC(Delta, ZSTD(3)), -- SMART 15, raw counter as the drive reports it
    smart_16_normalized  Nullable(Int16) CODEC(T64, ZSTD(3)),   -- SMART 16, vendor-normalised (higher is healthier)
    smart_16_raw         Nullable(Int64) CODEC(Delta, ZSTD(3)), -- SMART 16, raw counter as the drive reports it
    smart_17_normalized  Nullable(Int16) CODEC(T64, ZSTD(3)),   -- SMART 17, vendor-normalised (higher is healthier)
    smart_17_raw         Nullable(Int64) CODEC(Delta, ZSTD(3)), -- SMART 17, raw counter as the drive reports it
    smart_18_normalized  Nullable(Int16) CODEC(T64, ZSTD(3)),   -- SMART 18, vendor-normalised (higher is healthier)
    smart_18_raw         Nullable(Int64) CODEC(Delta, ZSTD(3)), -- SMART 18, raw counter as the drive reports it
    smart_22_normalized  Nullable(Int16) CODEC(T64, ZSTD(3)),   -- SMART 22, vendor-normalised (higher is healthier)
    smart_22_raw         Nullable(Int64) CODEC(Delta, ZSTD(3)), -- SMART 22, raw counter as the drive reports it
    smart_23_normalized  Nullable(Int16) CODEC(T64, ZSTD(3)),   -- SMART 23, vendor-normalised (higher is healthier)
    smart_23_raw         Nullable(Int64) CODEC(Delta, ZSTD(3)), -- SMART 23, raw counter as the drive reports it
    smart_24_normalized  Nullable(Int16) CODEC(T64, ZSTD(3)),   -- SMART 24, vendor-normalised (higher is healthier)
    smart_24_raw         Nullable(Int64) CODEC(Delta, ZSTD(3)), -- SMART 24, raw counter as the drive reports it
    smart_27_normalized  Nullable(Int16) CODEC(T64, ZSTD(3)),   -- SMART 27, vendor-normalised (higher is healthier)
    smart_27_raw         Nullable(Int64) CODEC(Delta, ZSTD(3)), -- SMART 27, raw counter as the drive reports it
    smart_71_normalized  Nullable(Int16) CODEC(T64, ZSTD(3)),   -- SMART 71, vendor-normalised (higher is healthier)
    smart_71_raw         Nullable(Int64) CODEC(Delta, ZSTD(3)), -- SMART 71, raw counter as the drive reports it
    smart_82_normalized  Nullable(Int16) CODEC(T64, ZSTD(3)),   -- SMART 82, vendor-normalised (higher is healthier)
    smart_82_raw         Nullable(Int64) CODEC(Delta, ZSTD(3)), -- SMART 82, raw counter as the drive reports it
    smart_90_normalized  Nullable(Int16) CODEC(T64, ZSTD(3)),   -- SMART 90, vendor-normalised (higher is healthier)
    smart_90_raw         Nullable(Int64) CODEC(Delta, ZSTD(3)), -- SMART 90, raw counter as the drive reports it
    smart_160_normalized Nullable(Int16) CODEC(T64, ZSTD(3)),   -- SMART 160, vendor-normalised (higher is healthier)
    smart_160_raw        Nullable(Int64) CODEC(Delta, ZSTD(3)), -- SMART 160, raw counter as the drive reports it
    smart_161_normalized Nullable(Int16) CODEC(T64, ZSTD(3)),   -- SMART 161, vendor-normalised (higher is healthier)
    smart_161_raw        Nullable(Int64) CODEC(Delta, ZSTD(3)), -- SMART 161, raw counter as the drive reports it
    smart_163_normalized Nullable(Int16) CODEC(T64, ZSTD(3)),   -- SMART 163, vendor-normalised (higher is healthier)
    smart_163_raw        Nullable(Int64) CODEC(Delta, ZSTD(3)), -- SMART 163, raw counter as the drive reports it
    smart_164_normalized Nullable(Int16) CODEC(T64, ZSTD(3)),   -- SMART 164, vendor-normalised (higher is healthier)
    smart_164_raw        Nullable(Int64) CODEC(Delta, ZSTD(3)), -- SMART 164, raw counter as the drive reports it
    smart_165_normalized Nullable(Int16) CODEC(T64, ZSTD(3)),   -- SMART 165, vendor-normalised (higher is healthier)
    smart_165_raw        Nullable(Int64) CODEC(Delta, ZSTD(3)), -- SMART 165, raw counter as the drive reports it
    smart_166_normalized Nullable(Int16) CODEC(T64, ZSTD(3)),   -- SMART 166, vendor-normalised (higher is healthier)
    smart_166_raw        Nullable(Int64) CODEC(Delta, ZSTD(3)), -- SMART 166, raw counter as the drive reports it
    smart_167_normalized Nullable(Int16) CODEC(T64, ZSTD(3)),   -- SMART 167, vendor-normalised (higher is healthier)
    smart_167_raw        Nullable(Int64) CODEC(Delta, ZSTD(3)), -- SMART 167, raw counter as the drive reports it
    smart_168_normalized Nullable(Int16) CODEC(T64, ZSTD(3)),   -- SMART 168, vendor-normalised (higher is healthier)
    smart_168_raw        Nullable(Int64) CODEC(Delta, ZSTD(3)), -- SMART 168, raw counter as the drive reports it
    smart_169_normalized Nullable(Int16) CODEC(T64, ZSTD(3)),   -- SMART 169, vendor-normalised (higher is healthier)
    smart_169_raw        Nullable(Int64) CODEC(Delta, ZSTD(3)), -- SMART 169, raw counter as the drive reports it
    smart_170_normalized Nullable(Int16) CODEC(T64, ZSTD(3)),   -- SMART 170, vendor-normalised (higher is healthier)
    smart_170_raw        Nullable(Int64) CODEC(Delta, ZSTD(3)), -- SMART 170, raw counter as the drive reports it
    smart_171_normalized Nullable(Int16) CODEC(T64, ZSTD(3)),   -- SMART 171, vendor-normalised (higher is healthier)
    smart_171_raw        Nullable(Int64) CODEC(Delta, ZSTD(3)), -- SMART 171, raw counter as the drive reports it
    smart_172_normalized Nullable(Int16) CODEC(T64, ZSTD(3)),   -- SMART 172, vendor-normalised (higher is healthier)
    smart_172_raw        Nullable(Int64) CODEC(Delta, ZSTD(3)), -- SMART 172, raw counter as the drive reports it
    smart_173_normalized Nullable(Int16) CODEC(T64, ZSTD(3)),   -- SMART 173, vendor-normalised (higher is healthier)
    smart_173_raw        Nullable(Int64) CODEC(Delta, ZSTD(3)), -- SMART 173, raw counter as the drive reports it
    smart_174_normalized Nullable(Int16) CODEC(T64, ZSTD(3)),   -- SMART 174, vendor-normalised (higher is healthier)
    smart_174_raw        Nullable(Int64) CODEC(Delta, ZSTD(3)), -- SMART 174, raw counter as the drive reports it
    smart_175_normalized Nullable(Int16) CODEC(T64, ZSTD(3)),   -- SMART 175, vendor-normalised (higher is healthier)
    smart_175_raw        Nullable(Int64) CODEC(Delta, ZSTD(3)), -- SMART 175, raw counter as the drive reports it
    smart_176_normalized Nullable(Int16) CODEC(T64, ZSTD(3)),   -- SMART 176, vendor-normalised (higher is healthier)
    smart_176_raw        Nullable(Int64) CODEC(Delta, ZSTD(3)), -- SMART 176, raw counter as the drive reports it
    smart_177_normalized Nullable(Int16) CODEC(T64, ZSTD(3)),   -- SMART 177, vendor-normalised (higher is healthier)
    smart_177_raw        Nullable(Int64) CODEC(Delta, ZSTD(3)), -- SMART 177, raw counter as the drive reports it
    smart_178_normalized Nullable(Int16) CODEC(T64, ZSTD(3)),   -- SMART 178, vendor-normalised (higher is healthier)
    smart_178_raw        Nullable(Int64) CODEC(Delta, ZSTD(3)), -- SMART 178, raw counter as the drive reports it
    smart_179_normalized Nullable(Int16) CODEC(T64, ZSTD(3)),   -- SMART 179, vendor-normalised (higher is healthier)
    smart_179_raw        Nullable(Int64) CODEC(Delta, ZSTD(3)), -- SMART 179, raw counter as the drive reports it
    smart_180_normalized Nullable(Int16) CODEC(T64, ZSTD(3)),   -- SMART 180, vendor-normalised (higher is healthier)
    smart_180_raw        Nullable(Int64) CODEC(Delta, ZSTD(3)), -- SMART 180, raw counter as the drive reports it
    smart_181_normalized Nullable(Int16) CODEC(T64, ZSTD(3)),   -- SMART 181, vendor-normalised (higher is healthier)
    smart_181_raw        Nullable(Int64) CODEC(Delta, ZSTD(3)), -- SMART 181, raw counter as the drive reports it
    smart_182_normalized Nullable(Int16) CODEC(T64, ZSTD(3)),   -- SMART 182, vendor-normalised (higher is healthier)
    smart_182_raw        Nullable(Int64) CODEC(Delta, ZSTD(3)), -- SMART 182, raw counter as the drive reports it
    smart_183_normalized Nullable(Int16) CODEC(T64, ZSTD(3)),   -- SMART 183, vendor-normalised (higher is healthier)
    smart_183_raw        Nullable(Int64) CODEC(Delta, ZSTD(3)), -- SMART 183, raw counter as the drive reports it
    smart_184_normalized Nullable(Int16) CODEC(T64, ZSTD(3)),   -- SMART 184, vendor-normalised (higher is healthier)
    smart_184_raw        Nullable(Int64) CODEC(Delta, ZSTD(3)), -- SMART 184, raw counter as the drive reports it
    smart_187_normalized Nullable(Int16) CODEC(T64, ZSTD(3)),   -- SMART 187, vendor-normalised (higher is healthier)
    smart_187_raw        Nullable(Int64) CODEC(Delta, ZSTD(3)), -- SMART 187, raw counter as the drive reports it
    smart_188_normalized Nullable(Int16) CODEC(T64, ZSTD(3)),   -- SMART 188, vendor-normalised (higher is healthier)
    smart_188_raw        Nullable(Int64) CODEC(Delta, ZSTD(3)), -- SMART 188, raw counter as the drive reports it
    smart_189_normalized Nullable(Int16) CODEC(T64, ZSTD(3)),   -- SMART 189, vendor-normalised (higher is healthier)
    smart_189_raw        Nullable(Int64) CODEC(Delta, ZSTD(3)), -- SMART 189, raw counter as the drive reports it
    smart_190_normalized Nullable(Int16) CODEC(T64, ZSTD(3)),   -- SMART 190, vendor-normalised (higher is healthier)
    smart_190_raw        Nullable(Int64) CODEC(Delta, ZSTD(3)), -- SMART 190, raw counter as the drive reports it
    smart_191_normalized Nullable(Int16) CODEC(T64, ZSTD(3)),   -- SMART 191, vendor-normalised (higher is healthier)
    smart_191_raw        Nullable(Int64) CODEC(Delta, ZSTD(3)), -- SMART 191, raw counter as the drive reports it
    smart_192_normalized Nullable(Int16) CODEC(T64, ZSTD(3)),   -- SMART 192, vendor-normalised (higher is healthier)
    smart_192_raw        Nullable(Int64) CODEC(Delta, ZSTD(3)), -- SMART 192, raw counter as the drive reports it
    smart_193_normalized Nullable(Int16) CODEC(T64, ZSTD(3)),   -- SMART 193, vendor-normalised (higher is healthier)
    smart_193_raw        Nullable(Int64) CODEC(Delta, ZSTD(3)), -- SMART 193, raw counter as the drive reports it
    smart_194_normalized Nullable(Int16) CODEC(T64, ZSTD(3)),   -- SMART 194, vendor-normalised (higher is healthier)
    smart_194_raw        Nullable(Int64) CODEC(Delta, ZSTD(3)), -- SMART 194, raw counter as the drive reports it
    smart_195_normalized Nullable(Int16) CODEC(T64, ZSTD(3)),   -- SMART 195, vendor-normalised (higher is healthier)
    smart_195_raw        Nullable(Int64) CODEC(Delta, ZSTD(3)), -- SMART 195, raw counter as the drive reports it
    smart_196_normalized Nullable(Int16) CODEC(T64, ZSTD(3)),   -- SMART 196, vendor-normalised (higher is healthier)
    smart_196_raw        Nullable(Int64) CODEC(Delta, ZSTD(3)), -- SMART 196, raw counter as the drive reports it
    smart_197_normalized Nullable(Int16) CODEC(T64, ZSTD(3)),   -- SMART 197, vendor-normalised (higher is healthier)
    smart_197_raw        Nullable(Int64) CODEC(Delta, ZSTD(3)), -- SMART 197, raw counter as the drive reports it
    smart_198_normalized Nullable(Int16) CODEC(T64, ZSTD(3)),   -- SMART 198, vendor-normalised (higher is healthier)
    smart_198_raw        Nullable(Int64) CODEC(Delta, ZSTD(3)), -- SMART 198, raw counter as the drive reports it
    smart_199_normalized Nullable(Int16) CODEC(T64, ZSTD(3)),   -- SMART 199, vendor-normalised (higher is healthier)
    smart_199_raw        Nullable(Int64) CODEC(Delta, ZSTD(3)), -- SMART 199, raw counter as the drive reports it
    smart_200_normalized Nullable(Int16) CODEC(T64, ZSTD(3)),   -- SMART 200, vendor-normalised (higher is healthier)
    smart_200_raw        Nullable(Int64) CODEC(Delta, ZSTD(3)), -- SMART 200, raw counter as the drive reports it
    smart_201_normalized Nullable(Int16) CODEC(T64, ZSTD(3)),   -- SMART 201, vendor-normalised (higher is healthier)
    smart_201_raw        Nullable(Int64) CODEC(Delta, ZSTD(3)), -- SMART 201, raw counter as the drive reports it
    smart_202_normalized Nullable(Int16) CODEC(T64, ZSTD(3)),   -- SMART 202, vendor-normalised (higher is healthier)
    smart_202_raw        Nullable(Int64) CODEC(Delta, ZSTD(3)), -- SMART 202, raw counter as the drive reports it
    smart_206_normalized Nullable(Int16) CODEC(T64, ZSTD(3)),   -- SMART 206, vendor-normalised (higher is healthier)
    smart_206_raw        Nullable(Int64) CODEC(Delta, ZSTD(3)), -- SMART 206, raw counter as the drive reports it
    smart_210_normalized Nullable(Int16) CODEC(T64, ZSTD(3)),   -- SMART 210, vendor-normalised (higher is healthier)
    smart_210_raw        Nullable(Int64) CODEC(Delta, ZSTD(3)), -- SMART 210, raw counter as the drive reports it
    smart_211_normalized Nullable(Int16) CODEC(T64, ZSTD(3)),   -- SMART 211, vendor-normalised (higher is healthier)
    smart_211_raw        Nullable(Int64) CODEC(Delta, ZSTD(3)), -- SMART 211, raw counter as the drive reports it
    smart_212_normalized Nullable(Int16) CODEC(T64, ZSTD(3)),   -- SMART 212, vendor-normalised (higher is healthier)
    smart_212_raw        Nullable(Int64) CODEC(Delta, ZSTD(3)), -- SMART 212, raw counter as the drive reports it
    smart_218_normalized Nullable(Int16) CODEC(T64, ZSTD(3)),   -- SMART 218, vendor-normalised (higher is healthier)
    smart_218_raw        Nullable(Int64) CODEC(Delta, ZSTD(3)), -- SMART 218, raw counter as the drive reports it
    smart_220_normalized Nullable(Int16) CODEC(T64, ZSTD(3)),   -- SMART 220, vendor-normalised (higher is healthier)
    smart_220_raw        Nullable(Int64) CODEC(Delta, ZSTD(3)), -- SMART 220, raw counter as the drive reports it
    smart_222_normalized Nullable(Int16) CODEC(T64, ZSTD(3)),   -- SMART 222, vendor-normalised (higher is healthier)
    smart_222_raw        Nullable(Int64) CODEC(Delta, ZSTD(3)), -- SMART 222, raw counter as the drive reports it
    smart_223_normalized Nullable(Int16) CODEC(T64, ZSTD(3)),   -- SMART 223, vendor-normalised (higher is healthier)
    smart_223_raw        Nullable(Int64) CODEC(Delta, ZSTD(3)), -- SMART 223, raw counter as the drive reports it
    smart_224_normalized Nullable(Int16) CODEC(T64, ZSTD(3)),   -- SMART 224, vendor-normalised (higher is healthier)
    smart_224_raw        Nullable(Int64) CODEC(Delta, ZSTD(3)), -- SMART 224, raw counter as the drive reports it
    smart_225_normalized Nullable(Int16) CODEC(T64, ZSTD(3)),   -- SMART 225, vendor-normalised (higher is healthier)
    smart_225_raw        Nullable(Int64) CODEC(Delta, ZSTD(3)), -- SMART 225, raw counter as the drive reports it
    smart_226_normalized Nullable(Int16) CODEC(T64, ZSTD(3)),   -- SMART 226, vendor-normalised (higher is healthier)
    smart_226_raw        Nullable(Int64) CODEC(Delta, ZSTD(3)), -- SMART 226, raw counter as the drive reports it
    smart_230_normalized Nullable(Int16) CODEC(T64, ZSTD(3)),   -- SMART 230, vendor-normalised (higher is healthier)
    smart_230_raw        Nullable(Int64) CODEC(Delta, ZSTD(3)), -- SMART 230, raw counter as the drive reports it
    smart_231_normalized Nullable(Int16) CODEC(T64, ZSTD(3)),   -- SMART 231, vendor-normalised (higher is healthier)
    smart_231_raw        Nullable(Int64) CODEC(Delta, ZSTD(3)), -- SMART 231, raw counter as the drive reports it
    smart_232_normalized Nullable(Int16) CODEC(T64, ZSTD(3)),   -- SMART 232, vendor-normalised (higher is healthier)
    smart_232_raw        Nullable(Int64) CODEC(Delta, ZSTD(3)), -- SMART 232, raw counter as the drive reports it
    smart_233_normalized Nullable(Int16) CODEC(T64, ZSTD(3)),   -- SMART 233, vendor-normalised (higher is healthier)
    smart_233_raw        Nullable(Int64) CODEC(Delta, ZSTD(3)), -- SMART 233, raw counter as the drive reports it
    smart_234_normalized Nullable(Int16) CODEC(T64, ZSTD(3)),   -- SMART 234, vendor-normalised (higher is healthier)
    smart_234_raw        Nullable(Int64) CODEC(Delta, ZSTD(3)), -- SMART 234, raw counter as the drive reports it
    smart_235_normalized Nullable(Int16) CODEC(T64, ZSTD(3)),   -- SMART 235, vendor-normalised (higher is healthier)
    smart_235_raw        Nullable(Int64) CODEC(Delta, ZSTD(3)), -- SMART 235, raw counter as the drive reports it
    smart_240_normalized Nullable(Int16) CODEC(T64, ZSTD(3)),   -- SMART 240, vendor-normalised (higher is healthier)
    smart_240_raw        Nullable(Int64) CODEC(Delta, ZSTD(3)), -- SMART 240, raw counter as the drive reports it
    smart_241_normalized Nullable(Int16) CODEC(T64, ZSTD(3)),   -- SMART 241, vendor-normalised (higher is healthier)
    smart_241_raw        Nullable(Int64) CODEC(Delta, ZSTD(3)), -- SMART 241, raw counter as the drive reports it
    smart_242_normalized Nullable(Int16) CODEC(T64, ZSTD(3)),   -- SMART 242, vendor-normalised (higher is healthier)
    smart_242_raw        Nullable(Int64) CODEC(Delta, ZSTD(3)), -- SMART 242, raw counter as the drive reports it
    smart_244_normalized Nullable(Int16) CODEC(T64, ZSTD(3)),   -- SMART 244, vendor-normalised (higher is healthier)
    smart_244_raw        Nullable(Int64) CODEC(Delta, ZSTD(3)), -- SMART 244, raw counter as the drive reports it
    smart_245_normalized Nullable(Int16) CODEC(T64, ZSTD(3)),   -- SMART 245, vendor-normalised (higher is healthier)
    smart_245_raw        Nullable(Int64) CODEC(Delta, ZSTD(3)), -- SMART 245, raw counter as the drive reports it
    smart_246_normalized Nullable(Int16) CODEC(T64, ZSTD(3)),   -- SMART 246, vendor-normalised (higher is healthier)
    smart_246_raw        Nullable(Int64) CODEC(Delta, ZSTD(3)), -- SMART 246, raw counter as the drive reports it
    smart_247_normalized Nullable(Int16) CODEC(T64, ZSTD(3)),   -- SMART 247, vendor-normalised (higher is healthier)
    smart_247_raw        Nullable(Int64) CODEC(Delta, ZSTD(3)), -- SMART 247, raw counter as the drive reports it
    smart_248_normalized Nullable(Int16) CODEC(T64, ZSTD(3)),   -- SMART 248, vendor-normalised (higher is healthier)
    smart_248_raw        Nullable(Int64) CODEC(Delta, ZSTD(3)), -- SMART 248, raw counter as the drive reports it
    smart_250_normalized Nullable(Int16) CODEC(T64, ZSTD(3)),   -- SMART 250, vendor-normalised (higher is healthier)
    smart_250_raw        Nullable(Int64) CODEC(Delta, ZSTD(3)), -- SMART 250, raw counter as the drive reports it
    smart_251_normalized Nullable(Int16) CODEC(T64, ZSTD(3)),   -- SMART 251, vendor-normalised (higher is healthier)
    smart_251_raw        Nullable(Int64) CODEC(Delta, ZSTD(3)), -- SMART 251, raw counter as the drive reports it
    smart_252_normalized Nullable(Int16) CODEC(T64, ZSTD(3)),   -- SMART 252, vendor-normalised (higher is healthier)
    smart_252_raw        Nullable(Int64) CODEC(Delta, ZSTD(3)), -- SMART 252, raw counter as the drive reports it
    smart_254_normalized Nullable(Int16) CODEC(T64, ZSTD(3)),   -- SMART 254, vendor-normalised (higher is healthier)
    smart_254_raw        Nullable(Int64) CODEC(Delta, ZSTD(3)), -- SMART 254, raw counter as the drive reports it
    smart_255_normalized Nullable(Int16) CODEC(T64, ZSTD(3)),   -- SMART 255, vendor-normalised (higher is healthier)
    smart_255_raw        Nullable(Int64) CODEC(Delta, ZSTD(3))  -- SMART 255, raw counter as the drive reports it
)
-- Codecs, measured: 19,452,134 bytes to 11,106,891 for one day, 43% less. The sort key is why -
-- a drive's whole life is contiguous, its SMART counters climb by a little each day, and Delta
-- turns "power-on hours went up by 24 again" into almost nothing.
ENGINE = ReplacingMergeTree
-- Model first because that is the question this dataset exists to answer - which drives fail - and
-- it is cheap, a few hundred distinct values. Then serial, which puts every day of one drive's life
-- in one run, and then date to order that life.
ORDER BY (model, serial_number, date)
SETTINGS disk = 'datasets', min_bytes_for_wide_part = '1Gi', refresh_parts_interval = 86400;

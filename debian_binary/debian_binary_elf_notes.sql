-- Every ELF note of every ELF object in debian_binary_elf: readelf -n, with the descriptor as
-- raw bytes.
--
-- A note is (owner, type, description). The ones decoded into debian_binary_elf are GNU 3 (the
-- build ID), GNU 1 (the ABI tag), GNU 5 (properties) and FDO 0xcafe1a7e (3405650558, systemd's
-- package metadata). The rest are here as they are: stapsdt 3 are SystemTap/USDT probe points,
-- one per probe, with provider and name as strings inside `description`; Go 4 is the Go build
-- ID; Linux notes in kernel modules; AMDGPU 32 is the code object's msgpack metadata.
ATTACH TABLE datasets.debian_binary_elf_notes UUID '82b48ea7-e6cd-547a-a469-1441cc6588d0'
(
    sha256 FixedString(32),
    section LowCardinality(String),
    number UInt32,
    owner LowCardinality(String),
    type UInt32,
    description String
)
ENGINE = MergeTree
ORDER BY (sha256, section, number)
SETTINGS disk = 'datasets', refresh_parts_interval = 86400;

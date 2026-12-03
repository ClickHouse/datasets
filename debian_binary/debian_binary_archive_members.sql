-- The members of every static library (.a) and the payload of every compressed kernel module
-- (.ko.xz) in debian_binary_files: the ELF objects inside other files.
--
-- `container_sha256` is the archive's - debian_binary_files.sha256 - and `sha256` the member's,
-- which is debian_binary_elf.sha256 when `kind` is 'elf'. `container` is 'ar' or 'xz'. For 'ar',
-- `name` is the member's file name with GNU and BSD long names resolved, `offset` is where its
-- bytes start in the archive, and mtime, uid, gid and mode are the ar header's (usually zero:
-- Debian builds deterministic archives). `kind` is 'elf', 'llvm_bitcode' (LTO objects), 'index'
-- (the symbol table '/' and the long-name table '//'), 'other', or 'error' with `error` saying
-- why reading stopped there.
ATTACH TABLE datasets.debian_binary_archive_members UUID '0aa1f291-146e-58fb-8d02-a74a81afdc39'
(
    container_sha256 FixedString(32),
    container LowCardinality(String),
    number UInt32,
    name String,
    offset UInt64,
    size UInt64,
    mtime UInt64,
    uid UInt32,
    gid UInt32,
    mode UInt32,
    kind LowCardinality(String),
    sha256 FixedString(32),
    error String
)
ENGINE = MergeTree
ORDER BY (container_sha256, number)
SETTINGS disk = 'datasets', refresh_parts_interval = 86400;

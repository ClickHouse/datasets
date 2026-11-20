-- Reverse DNS (PTR) records for the public IPv4 address space, scanned September 2023 through
-- Cloudflare's DNS-over-HTTPS resolver. One row per address that answered; see README.md.
--
-- The column names are flattened from the source, where the DNS response header lived in a tuple
-- called `t` and the columns were therefore named `t.Status`, `t.TC` and so on - a spelling that
-- collides with ClickHouse's own subcolumn syntax and has to be backticked in every query.
--
-- `x` and `y` are the address seen as a point on a 65536x65536 square, and they are what makes the
-- map at reversedns.space possible. An IPv4 address is 32 bits; mortonDecode(2, ...) splits those
-- bits into two 16-bit coordinates by taking alternate bits - the even-numbered bits become `x` and
-- the odd-numbered ones `y`. That is the Z-order (Morton) curve, and its useful property is that
-- addresses numerically close together stay close together on the plane: a /16 is exactly one
-- 256x256 block, a /24 a 16x16 one, and an /8 a 4096x4096 quadrant. Plot one pixel per address and
-- the allocation structure of the Internet appears as nested squares rather than as 4 billion
-- unrelated dots, which a plain row-major layout (x = low 16 bits, y = high 16 bits) would give.
--
-- They cost nothing to keep: both are ALIAS, derived from `ip` on read, so they are not stored. The
-- two minmax indexes are what makes them fast to filter on - the table is sorted by `ip`, so any
-- granule covers a contiguous range of addresses, which is a bounded box in (x, y).
ATTACH TABLE datasets.reversedns UUID '3fba6868-7ace-515e-ba97-bf3301215e2a'
(
    -- When this particular address was looked up, to the second. The scan ran for ten days, so this
    -- is the progress of the scan across the address space, not a property of the record.
    time DateTime,
    ip IPv4,
    -- DNS RCODE of the response. Only two occur here: 0 = NOERROR (a PTR name, in `domain`) and
    -- 3 = NXDOMAIN (the address has no reverse name).
    status UInt8,
    -- The PTR name, with the trailing dot removed. Empty when status = 3, and also for the 872,366
    -- addresses that answered NOERROR with no name in the answer section.
    domain String,
    -- The remaining flags of the DNS response header. Four of the five never vary in this scan
    -- (tc and cd are always false, rd and ra always true); only `ad` does, on 0.18% of rows. They
    -- are kept so the import is a faithful copy of what the resolver returned.
    tc Bool,    -- truncated
    rd Bool,    -- recursion desired
    ra Bool,    -- recursion available
    ad Bool,    -- authenticated data (DNSSEC-validated)
    cd Bool,    -- checking disabled
    x UInt32 ALIAS mortonDecode(2, toUInt32(ip)).1,
    y UInt32 ALIAS mortonDecode(2, toUInt32(ip)).2,
    INDEX idx_x mortonDecode(2, toUInt32(ip)).1 TYPE minmax,
    INDEX idx_y mortonDecode(2, toUInt32(ip)).2 TYPE minmax,
    -- Hostnames are the point of the dataset and `domain LIKE '%clickhouse%'` is the obvious first
    -- query, but LIKE does not read a text index - only hasToken and friends do. The tokenizer
    -- splits on non-alphanumerics, so a name resolves into its labels and the parts of them:
    -- hasToken(domain, 'clickhouse') finds every host under any clickhouse.* without a full scan.
    INDEX idx_domain domain TYPE text(tokenizer = 'splitByNonAlpha', preprocessor = lowerUTF8(domain)) GRANULARITY 1
)
ENGINE = MergeTree
ORDER BY ip
SETTINGS disk = 'datasets', refresh_parts_interval = 86400;

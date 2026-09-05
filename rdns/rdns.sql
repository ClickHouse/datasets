-- Reverse DNS (PTR) records of the entire public IPv4 address space, resolved through Cloudflare DNS over HTTPS.
-- One row per IP address and scan (status 0 = NOERROR with the PTR name in domain, 3 = NXDOMAIN, ...).
ATTACH TABLE datasets.rdns UUID '4da54d94-15bd-5c43-8fc9-9b1270887bf1'
(
    time DateTime,
    ip IPv4,
    status UInt8,
    domain String,
    ttl UInt32,
    x UInt32 ALIAS mortonDecode(2, toUInt32(ip)).1,
    y UInt32 ALIAS mortonDecode(2, toUInt32(ip)).2,
    INDEX idx_x mortonDecode(2, toUInt32(ip)).1 TYPE minmax,
    INDEX idx_y mortonDecode(2, toUInt32(ip)).2 TYPE minmax
)
ENGINE = MergeTree
PARTITION BY intDiv(toUInt32(ip), 268435456)
ORDER BY (ip, time)
SETTINGS disk = 'datasets', refresh_parts_interval = 60;

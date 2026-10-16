-- The protocol breakdown of every trace: what the traffic on the link was actually made of.
--
-- This is the table that makes the archive worth having. Twenty-seven years of the same
-- measurement on the same link is the clearest public record of how internet traffic composition
-- changed - the rise of HTTP, its replacement by HTTPS, the collapse of SMTP and FTP, and the
-- arrival of QUIC as 'udp/https'.
--
-- The report is a tree, written as indentation: total and ip at depth 1, tcp and udp and icmp at
-- 2, http and https and dns at 3. The names repeat across branches - 'dns' and 'https' each appear
-- under both tcp and udp, at the same depth - so 'parent' is carried alongside 'depth', and
-- without it those rows are indistinguishable and a GROUP BY protocol silently adds them together.
--
-- The rows at each depth sum to their parent, so summing a whole trace without filtering on depth
-- counts the same bytes several times over.
ATTACH TABLE datasets.mawi_protocols UUID 'ac3a18c1-5328-5ee1-ac08-130e0f57928a'
(
    samplepoint LowCardinality(String),
    trace_id String,
    protocol LowCardinality(String),            -- total, ip, tcp, udp, icmp, http, https, dns, ...
    parent LowCardinality(String),              -- the enclosing branch; '' at the top level
    depth UInt8,                                -- 1 = total/ip, 2 = transport, 3 = application
    packets Float64,
    packets_pct Float32,
    bytes Float64,
    bytes_pct Float32,
    bytes_per_packet Float32
)
ENGINE = MergeTree
ORDER BY (samplepoint, trace_id, depth, parent, protocol)
SETTINGS disk = 'datasets', refresh_parts_interval = 3600;

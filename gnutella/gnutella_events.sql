-- Everything one Gnutella peer at the University of Leipzig saw, 17 March - 23 April 2004: the
-- connections other peers made to it and every ping, pong, query and query hit they sent it. For
-- 36 of the 37 days only the first part of the day survives (see gnutella_traces). IP addresses
-- are pseudonymised by the source; gnutella_ip_countries maps them to countries.
ATTACH TABLE datasets.gnutella_events UUID 'ebb74f8a-cf8b-58dd-88eb-c1f61791e5fb'
(
    trace Date COMMENT 'the daily trace file the event is from (gnutella_traces.trace)',
    time DateTime('UTC'),
    type LowCardinality(String) COMMENT 'CONNECT, CLOSE, PING, PONG, QUERY or HIT',
    guid Nullable(String) COMMENT 'message id in hex, as the logger printed it (leading zeros of each byte dropped, so not always 32 digits); messages only',
    hops Nullable(UInt8) COMMENT 'overlay hops the message had travelled',
    ttl Nullable(UInt8) COMMENT 'hops it was still allowed to travel',
    payload Nullable(UInt32) COMMENT 'payload size from the message header, bytes',
    con Nullable(IPv4) COMMENT 'the directly connected peer the message arrived from',
    ip IPv4 COMMENT 'the peer the event is about: the message''s originator (= con for PING and QUERY), or the peer that connected or closed',
    port Nullable(UInt16) COMMENT 'PONG, HIT, CONNECT',
    speed Nullable(UInt32) COMMENT 'QUERY: minimum speed asked for; HIT: the responder''s speed, kbit/s',
    files Nullable(UInt32) COMMENT 'PONG: files the peer shares',
    bytes Nullable(UInt64) COMMENT 'PONG: the size of what it shares, as the peer reported it (the protocol says kilobytes)',
    query Nullable(String) COMMENT 'QUERY: the search string, raw bytes in the sender''s encoding',
    extension Nullable(String) COMMENT 'QUERY: the extension block (urn:, GGEP, XML), raw; NULL when the line had none',
    results Nullable(UInt16) COMMENT 'HIT: the number of results the message said it carried',
    hits Array(Tuple(size UInt64, sha1 String, name String)) COMMENT 'HIT: the results, file size, base32 SHA-1 (- when none) and file name',
    up Nullable(DateTime('UTC')) COMMENT 'CONNECT: when the peer says it was started',
    mode LowCardinality(Nullable(String)) COMMENT 'CONNECT: N normal peer, U ultrapeer, L leaf',
    client LowCardinality(Nullable(String)) COMMENT 'CONNECT: the client software and version from the handshake'
)
ENGINE = MergeTree
ORDER BY (type, time)
SETTINGS disk = 'datasets', refresh_parts_interval = 43200;

#!/usr/bin/env python3
"""The processed table's columns from the crawler's log_line_us and metadata, in one place.

    metadata_columns.py processor   rewrite processor.sql with these columns (between markers)
    metadata_columns.py alter       print metadata_columns.sql: the ALTERs for the three tables

Each column is (name, type, expression over the raw row). The expression is CAST to the type, so the
view and the tables cannot disagree. Rows without metadata - every row crawled with the curl tool,
or with --legacy-format - get each type's default: empty strings and arrays, zeros, 1970-01-01.

Where a column describes one TLS connection, it is the last one the fetch made: the connection the
page came over, after redirects. tls_connections lists all of them. The older tls_* and certificate_*
columns parse the log and describe the first.
"""
import os
import re
import sys

HERE = os.path.dirname(os.path.abspath(__file__))

# Shared subexpressions: WITH aliases, not columns.
HELPERS = [
    ('m_lines', "arrayResize(splitByChar('\\n', log), length(log_line_us))"),
    ('m_tls', "JSONExtractArrayRaw(metadata, 'tls')"),
    ('m_tls_last', "m_tls[-1]"),
    ('m_chain', "JSONExtractArrayRaw(m_tls_last, 'chain')"),
    ('m_leaf', "m_chain[1]"),
    ('m_dns', "JSONExtractArrayRaw(metadata, 'dns')"),
]
DNS_QUESTIONS = [  # alias, name prefix, type
    ('m_q_a', '', 'A'), ('m_q_aaaa', '', 'AAAA'), ('m_q_ns', '', 'NS'), ('m_q_soa', '', 'SOA'),
    ('m_q_mx', '', 'MX'), ('m_q_txt', '', 'TXT'), ('m_q_caa', '', 'CAA'), ('m_q_https', '', 'HTTPS'),
    ('m_q_dmarc', '_dmarc', 'TXT'), ('m_q_mta_sts', '_mta-sts', 'TXT'), ('m_q_tls_rpt', '_smtp._tls', 'TXT'),
]
for alias, prefix, qtype in DNS_QUESTIONS:
    name = f"concat('{prefix}.', domain)" if prefix else 'domain'
    HELPERS.append((alias, f"arrayFirst(d -> JSONExtractString(d, 'type') = '{qtype}' AND JSONExtractString(d, 'name') = {name}, m_dns)"))


def answers(question, rrtype):
    """The data of the answer records of one type (CNAMEs on the way are records of their own)."""
    return (f"arrayMap(a -> JSONExtractString(a, 'data'), arrayFilter(a -> JSONExtractUInt(a, 'type') = {rrtype}, "
            f"JSONExtractArrayRaw({question}, 'response', 'Answer')))")


def txt(expr):
    """TXT data is quoted character-strings: "v=spf1 " "include:..." -> v=spf1 include:..."""
    return f"arrayMap(x -> replaceAll(replaceRegexpAll(x, '^\"|\"$', ''), '\" \"', ''), {expr})"


def unix(expr):
    """Seconds since the epoch as DateTime, clamped to its range (some certificates run to 9999)."""
    return f"toDateTime(least(greatest({expr}, 0), 4294967295))"


S = 'String'
LS = 'LowCardinality(String)'
COLUMNS = [
    # The raw columns, kept: the metadata has more than the columns below (the certificates' DER,
    # every DNS record with its TTL, all of libcurl's counters), and log_line_us times every line.
    ('log_line_us', 'Array(UInt32)', 'log_line_us'),
    ('metadata', S, 'metadata'),

    # Timing, from log_line_us: µs since the site started, one element per request of the fetch.
    ('request_times_us', 'Array(UInt32)', "arrayFilter((t, l) -> match(l, '^> [A-Z]+ \\\\S+ HTTP/'), log_line_us, m_lines)"),
    ('response_times_us', 'Array(UInt32)', "arrayFilter((t, l) -> startsWith(l, '< HTTP/'), log_line_us, m_lines)"),
    ('connected_times_us', 'Array(UInt32)', "arrayFilter((t, l) -> startsWith(l, '* Established connection to ') OR startsWith(l, '* Connected to '), log_line_us, m_lines)"),
    ('total_time_us', 'UInt32', 'log_line_us[-1]'),

    # From libcurl 8's log, which the old view did not read.
    ('resolved_addresses_ipv4', 'Array(IPv4)', "arrayMap(x -> toIPv4OrZero(x), arrayFilter(x -> x NOT IN ('', '(none)'), splitByString(', ', extract(log, '\\n\\\\* IPv4: ([^\\n]+)'))))"),
    ('resolved_addresses_ipv6', 'Array(IPv6)', "arrayMap(x -> toIPv6OrZero(x), arrayFilter(x -> x NOT IN ('', '(none)'), splitByString(', ', extract(log, '\\n\\\\* IPv6: ([^\\n]+)'))))"),
    ('tls_server_key_type', LS, "extract(log, '\\\\* SSL connection using \\\\S+ / \\\\S+ / \\\\S+ / (\\\\S+)')"),

    # What libcurl reports about the fetch.
    ('effective_url', S, "JSONExtractString(metadata, 'transfer', 'effective_url')"),
    ('num_connects', 'UInt16', "JSONExtractUInt(metadata, 'transfer', 'num_connects')"),
    ('body_wire_bytes', 'UInt64', "JSONExtractUInt(metadata, 'transfer', 'size_download')"),
    ('header_bytes', 'UInt32', "JSONExtractUInt(metadata, 'transfer', 'header_size')"),
    ('request_bytes', 'UInt32', "JSONExtractUInt(metadata, 'transfer', 'request_size')"),
    ('os_errno', 'UInt32', "JSONExtractUInt(metadata, 'transfer', 'os_errno')"),
    ('file_time', 'DateTime', unix("JSONExtractInt(metadata, 'transfer', 'filetime')")),
    ('curl_times_us', 'Tuple(queue UInt32, namelookup UInt32, connect UInt32, appconnect UInt32, pretransfer UInt32, posttransfer UInt32, starttransfer UInt32, redirect UInt32, total UInt32)',
     "JSONExtract(JSONExtractRaw(metadata, 'transfer', 'times_us'), 'Tuple(queue UInt32, namelookup UInt32, connect UInt32, appconnect UInt32, pretransfer UInt32, posttransfer UInt32, starttransfer UInt32, redirect UInt32, total UInt32)')"),

    # TLS, as OpenSSL saw it.
    ('tls_connections', 'Array(Tuple(start_us UInt32, end_us UInt32, ip String, port UInt16, sni String, version String, cipher String, group String, alpn String, complete UInt8, verify_result UInt16, certificate_sha256 String))',
     "arrayMap(c -> (JSONExtractUInt(c, 'start_us'), JSONExtractUInt(c, 'end_us'), JSONExtractString(c, 'ip'), JSONExtractUInt(c, 'port'), JSONExtractString(c, 'sni'), "
     "JSONExtractString(c, 'version'), JSONExtractString(c, 'cipher'), JSONExtractString(c, 'group'), JSONExtractString(c, 'alpn'), JSONExtractBool(c, 'complete'), "
     "JSONExtractUInt(c, 'verify_result'), JSONExtractString(JSONExtractArrayRaw(c, 'chain')[1], 'sha256')), m_tls)"),
    ('tls_cipher_iana', LS, "JSONExtractString(m_tls_last, 'cipher_iana')"),
    ('tls_peer_signature', LS, "JSONExtractString(m_tls_last, 'peer_signature')"),
    ('tls_peer_tmp_key', LS, "JSONExtractString(m_tls_last, 'peer_tmp_key_type')"),
    ('tls_server_extensions', 'Array(UInt16)', "arrayMap(e -> JSONExtractUInt(e, 'type'), JSONExtractArrayRaw(m_tls_last, 'server_extensions'))"),
    ('tls_session_reused', 'UInt8', "JSONExtractBool(m_tls_last, 'session_reused')"),
    ('tls_handshake_us', 'UInt32', "JSONExtractUInt(m_tls_last, 'end_us') - JSONExtractUInt(m_tls_last, 'start_us')"),
    ('tls_verify_result', 'UInt16', "JSONExtractUInt(m_tls_last, 'verify_result')"),
    ('tls_verify_error', S, "JSONExtractString(m_tls_last, 'verify_error')"),
    ('tls_alerts', 'Array(String)', "arrayFlatten(arrayMap(c -> arrayMap(a -> concat(if(JSONExtractBool(a, 'received'), 'received ', 'sent '), JSONExtractString(a, 'text')), JSONExtractArrayRaw(c, 'alerts')), m_tls))"),
    ('ocsp_stapled', 'UInt8', "JSONType(m_tls_last, 'ocsp') = 'Object'"),
    ('ocsp_cert_status', LS, "JSONExtractString(m_tls_last, 'ocsp', 'cert_status')"),
    ('ocsp_produced_at', 'DateTime', unix("JSONExtractInt(m_tls_last, 'ocsp', 'produced_at')")),
    ('ocsp_this_update', 'DateTime', unix("JSONExtractInt(m_tls_last, 'ocsp', 'this_update')")),
    ('ocsp_next_update', 'DateTime', unix("JSONExtractInt(m_tls_last, 'ocsp', 'next_update')")),
    ('scts', 'Array(Tuple(source String, log_id String, timestamp DateTime64(3)))',
     "arrayMap(s -> (JSONExtractString(s, 'source'), JSONExtractString(s, 'log_id'), fromUnixTimestamp64Milli(JSONExtractInt(s, 'timestamp_ms'))), JSONExtractArrayRaw(m_tls_last, 'scts'))"),

    # The server's certificate (the leaf of the last connection) and its chain.
    ('certificate_sha256', S, "JSONExtractString(m_leaf, 'sha256')"),
    ('certificate_spki_sha256', S, "JSONExtractString(m_leaf, 'spki_sha256')"),
    ('certificate_serial', S, "JSONExtractString(m_leaf, 'serial')"),
    ('certificate_subject', S, "JSONExtractString(m_leaf, 'subject')"),
    ('certificate_issuer_name', S, "JSONExtractString(m_leaf, 'issuer')"),
    ('certificate_not_before', 'DateTime', unix("JSONExtractInt(m_leaf, 'not_before')")),
    ('certificate_not_after', 'DateTime', unix("JSONExtractInt(m_leaf, 'not_after')")),
    ('certificate_key_type', LS, "JSONExtractString(m_leaf, 'key_type')"),
    ('certificate_key_bits', 'UInt16', "JSONExtractUInt(m_leaf, 'key_bits')"),
    ('certificate_key_group', LS, "JSONExtractString(m_leaf, 'key_group')"),
    ('certificate_signature_algorithm', LS, "JSONExtractString(m_leaf, 'signature_algorithm')"),
    ('certificate_san_dns', 'Array(String)', "JSONExtract(m_leaf, 'san_dns', 'Array(String)')"),
    ('certificate_san_ip', 'Array(String)', "JSONExtract(m_leaf, 'san_ip', 'Array(String)')"),
    ('certificate_policies', 'Array(String)', "JSONExtract(m_leaf, 'policies', 'Array(String)')"),
    # The CA/Browser Forum's policy identifiers: 2.23.140.1.1 extended, .2.2 organization, .2.3
    # individual, .2.1 domain validated.
    ('certificate_validation', LS,
     "multiIf(has(certificate_policies, '2.23.140.1.1'), 'EV', has(certificate_policies, '2.23.140.1.2.2'), 'OV', "
     "has(certificate_policies, '2.23.140.1.2.3'), 'IV', has(certificate_policies, '2.23.140.1.2.1'), 'DV', '')"),
    ('certificate_ocsp_urls', 'Array(String)', "JSONExtract(m_leaf, 'ocsp_urls', 'Array(String)')"),
    ('certificate_crl_urls', 'Array(String)', "JSONExtract(m_leaf, 'crl_urls', 'Array(String)')"),
    ('certificate_ca_issuers_urls', 'Array(String)', "JSONExtract(m_leaf, 'ca_issuers_urls', 'Array(String)')"),
    ('certificate_must_staple', 'UInt8', "JSONExtractBool(m_leaf, 'must_staple')"),
    ('certificate_extensions', 'Array(String)', "JSONExtract(m_leaf, 'extensions', 'Array(String)')"),
    ('certificate_chain', 'Array(Tuple(sha256 String, subject String, issuer String, not_before DateTime, not_after DateTime, key_type String, key_bits UInt16, signature_algorithm String, ca UInt8))',
     "arrayMap(x -> (JSONExtractString(x, 'sha256'), JSONExtractString(x, 'subject'), JSONExtractString(x, 'issuer'), "
     + unix("JSONExtractInt(x, 'not_before')") + ', ' + unix("JSONExtractInt(x, 'not_after')") + ', '
     "JSONExtractString(x, 'key_type'), JSONExtractUInt(x, 'key_bits'), JSONExtractString(x, 'signature_algorithm'), JSONExtractBool(x, 'ca')), m_chain)"),
    ('certificate_trust_anchor', S, "JSONExtractString(JSONExtractArrayRaw(m_tls_last, 'verified_chain')[-1], 'subject')"),
    ('certificate_trust_anchor_sha256', S, "JSONExtractString(JSONExtractArrayRaw(m_tls_last, 'verified_chain')[-1], 'sha256')"),

    # DNS, as the crawler's own DoH questions found it. dns_rcode is -1 where none was asked.
    ('dns_rcode', 'Int16', "if(m_q_a = '', -1, JSONExtractInt(m_q_a, 'response', 'Status'))"),
    ('dns_dnssec', 'UInt8', "JSONExtractBool(m_q_a, 'response', 'AD')"),
    ('dns_a', 'Array(IPv4)', f"arrayMap(x -> toIPv4OrZero(x), {answers('m_q_a', 1)})"),
    ('dns_a_ttl', 'UInt32', "JSONExtractUInt(arrayFilter(a -> JSONExtractUInt(a, 'type') = 1, JSONExtractArrayRaw(m_q_a, 'response', 'Answer'))[1], 'TTL')"),
    ('dns_cname', 'Array(String)', answers('m_q_a', 5)),
    ('dns_aaaa', 'Array(IPv6)', f"arrayMap(x -> toIPv6OrZero(x), {answers('m_q_aaaa', 28)})"),
    ('dns_ns', 'Array(String)', answers('m_q_ns', 2)),
    ('dns_soa', S, answers('m_q_soa', 6) + '[1]'),
    ('dns_mx', 'Array(Tuple(preference UInt16, exchange String))', f"arrayMap(x -> (toUInt16OrZero(splitByChar(' ', x)[1]), splitByChar(' ', x)[2]), {answers('m_q_mx', 15)})"),
    ('dns_txt', 'Array(String)', txt(answers('m_q_txt', 16))),
    ('dns_spf', S, "arrayFirst(x -> startsWith(lower(x), 'v=spf1'), dns_txt)"),
    ('dns_caa', 'Array(String)', answers('m_q_caa', 257)),
    ('dns_https', 'Array(String)', answers('m_q_https', 65)),
    ('dns_https_alpn', 'Array(String)', "arrayDistinct(arrayFilter(x -> x != '', arrayFlatten(arrayMap(x -> splitByChar(',', replaceAll(extract(x, 'alpn=(\"[^\"]*\"|\\\\S+)'), '\"', '')), dns_https))))"),
    ('dns_ech', 'UInt8', "arrayExists(x -> position(x, 'ech=') > 0, dns_https)"),
    ('dns_dmarc', S, f"arrayFirst(x -> startsWith(upper(x), 'V=DMARC1'), {txt(answers('m_q_dmarc', 16))})"),
    ('dns_dmarc_policy', LS, "lower(extract(dns_dmarc, '(?i)(?:^|;)\\\\s*p\\\\s*=\\\\s*(\\\\w+)'))"),
    ('dns_mta_sts', S, f"arrayFirst(x -> startsWith(upper(x), 'V=STSV1'), {txt(answers('m_q_mta_sts', 16))})"),
    ('dns_tls_rpt', S, f"arrayFirst(x -> startsWith(upper(x), 'V=TLSRPTV1'), {txt(answers('m_q_tls_rpt', 16))})"),
    ('dns_extended_errors', 'Array(String)', "arrayDistinct(arrayFlatten(arrayMap(d -> JSONExtract(d, 'response', 'Comment', 'Array(String)'), m_dns)))"),
    ('dns_failed_questions', 'UInt8', "arrayCount(d -> JSONExtractInt(d, 'http_code') != 200, m_dns)"),
]

BEGIN = '/* metadata columns, generated by metadata_columns.py */'
END = '/* end of metadata columns */'


def sql_literal(s):
    return "'" + s.replace('\\', '\\\\').replace("'", "\\'") + "'"


def with_block():
    parts = [f'{expr} AS {name}' for name, expr in HELPERS]
    parts += [f'CAST({expr}, {sql_literal(ctype)}) AS {name}' for name, ctype, expr in COLUMNS]
    return ', '.join(parts)


def processor():
    path = os.path.join(HERE, 'processor.sql')
    sql = open(path, 'rb').read().decode('latin-1')   # the view has raw bytes (\xFE\xFF) in it
    sql = re.sub(r', ' + re.escape(BEGIN) + r'.*?' + re.escape(END), '', sql, flags=re.S)   # a previous run
    names = ', '.join(name for name, _, _ in COLUMNS)
    marker_with = ', 1 SELECT '
    assert sql.count(marker_with) == 1, 'processor.sql: the end of the WITH clause is not where it was'
    sql = sql.replace(marker_with, f', {BEGIN} {with_block()} {END}{marker_with}')
    marker_from = ' FROM default.minicrawl'
    assert sql.count(marker_from) == 1, 'processor.sql: FROM default.minicrawl not found once'
    sql = sql.replace(marker_from, f', {BEGIN} {names} {END}{marker_from}')
    open(path, 'wb').write(sql.encode('latin-1'))


def alter():
    raw = [('log_line_us', 'Array(UInt32)'), ('metadata', 'String')]
    out = ['-- Generated by metadata_columns.py: the columns the crawler\'s metadata adds, for each table.',
           '-- Run once the import into datasets.minicrawl has finished; ADD COLUMN on these tables is a',
           '-- metadata-only change, existing rows read the defaults.', '',
           '-- Cloud service (MARKETING_CH_*): the raw table the crawler inserts into, first.',
           'ALTER TABLE default.minicrawl']
    out.append(',\n'.join(f'    ADD COLUMN IF NOT EXISTS {n} {t}' for n, t in raw) + ';')
    # tls_group is the view's other new column, read from the log by the hand-written part.
    processed = [('tls_group', 'LowCardinality(String)')] + [(n, t) for n, t, _ in COLUMNS]
    for table in ('default.minicrawl_processed', 'datasets.minicrawl'):
        out += ['', f'-- {"Cloud service: the table the view writes" if table.startswith("default") else "This writer: our copy (after the Cloud table, so the copy finds the columns)"}.',
                f'ALTER TABLE {table}']
        out.append(',\n'.join(f'    ADD COLUMN IF NOT EXISTS {n} {t}' for n, t in processed) + ';')
    open(os.path.join(HERE, 'metadata_columns.sql'), 'w').write('\n'.join(out) + '\n')


if __name__ == '__main__':
    {'processor': processor, 'alter': alter}[sys.argv[1]]()

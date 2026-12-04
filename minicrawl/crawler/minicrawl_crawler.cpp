// minicrawl-crawler: fetches the front page of every domain on its input, many at a time, and
// writes one row per domain: the crawl's raw table (default.minicrawl on the Cloud service) -
// date, rank, domain, log, content - and, unless --legacy-format, two more columns:
//
//     log_line_us Array(UInt32)  when each line of `log` was written, in µs since the site started
//     metadata    String         JSON: what libcurl reports about the transfer, every TLS
//                                connection's parameters and certificates as OpenSSL saw them, and
//                                the site's DNS records (see README.md for the fields)
//
// as RowBinary, for
//
//     minicrawl-crawler --date 2026-12-04 < domains.tsv |
//         clickhouse-client --query "INSERT INTO default.minicrawl FORMAT RowBinary"
//
// It replaces `parallel --jobs 100 curl -v -s -S --compressed --max-redirs 10 --max-time 10 -H
// 'User-Agent: ...' -L http://<domain> -o <domain>.out 2> <domain>.log`, one process per site, with
// libcurl's multi interface: each worker thread drives hundreds of transfers from one event loop,
// the CA store is parsed once per thread rather than once per site, and nothing touches the disk.
//
// THE LOG MUST READ LIKE THE CURL TOOL'S. The materialized view that parses the raw table
// (views.minicrawl_processor) takes most of its 120 columns out of `log` with regular
// expressions, so the transcript is rebuilt exactly as `curl -v` prints it - the prefixes, the
// "[N bytes data]" lines and their collapsing, and the "curl: (N) message" line the tool adds on
// failure - from the same debug callback the tool itself uses (src/tool_cb_dbg.c, TRACE_PLAIN).
// Everything this program learns beyond what the tool printed goes into `metadata`, never into
// `log`.
//
// Input: "rank<TAB>domain" lines (a bare domain is rank 0). Output: RowBinary on stdout. Progress
// on stderr.

#include <curl/curl.h>

#include "metadata.h"

#include <algorithm>
#include <atomic>
#include <chrono>
#include <cstdint>
#include <cstdio>
#include <cstdlib>
#include <cstring>
#include <ctime>
#include <iostream>
#include <memory>
#include <mutex>
#include <string>
#include <string_view>
#include <thread>
#include <unordered_map>
#include <vector>

namespace
{

struct DnsQuestion
{
    std::string prefix;   // "" for the domain itself, else e.g. "_dmarc"
    std::string type;     // A, AAAA, NS, ... as the JSON API takes it
};

struct Options
{
    std::string date;                    // YYYY-MM-DD; today (UTC) if empty
    size_t threads = 8;                  // event loops
    size_t parallel = 200;               // sites in flight per thread
    long timeout_ms = 10000;             // --max-time 10
    long connect_timeout_ms = 0;         // 0: libcurl's default (within the total)
    long max_redirs = 10;                // --max-redirs 10
    curl_off_t max_body = 0;             // 0: unlimited, as the tool ran; else --max-filesize
    long ip_resolve = CURL_IPRESOLVE_WHATEVER;
    std::string user_agent = "Mozilla/5.0 (X11; Ubuntu; Linux x86_64; rv:84.0) Gecko/20100101 Firefox/84.0";
    double rate = 0;                     // new sites per second, all threads; 0: no limit
    // DNS-over-HTTPS by default: it takes the system resolver's budget out of the way (see
    // RateLimiter) and the lookups are encrypted. Empty: the system resolver.
    std::string doh_url = "https://1.1.1.1/dns-query";
    bool verbose_progress = false;

    // The metadata column. --legacy-format turns all of it off and writes the five old columns.
    bool legacy_format = false;
    bool tls_details = true;             // OpenSSL's view of each handshake
    bool certificate_der = true;         // the certificates themselves, base64, in the chain
    bool request_ocsp = true;            // ask for a stapled OCSP response and SCTs in the handshake
    // DNS records, from a server speaking the JSON form of DoH (Cloudflare's and Google's do), on
    // the event loop alongside the fetch. Empty URL: no DNS records.
    std::string dns_json_url = "https://1.1.1.1/dns-query";
    std::vector<DnsQuestion> dns_questions = {
        {"", "A"}, {"", "AAAA"}, {"", "NS"}, {"", "SOA"}, {"", "MX"}, {"", "TXT"}, {"", "CAA"}, {"", "HTTPS"},
        {"_dmarc", "TXT"}, {"_mta-sts", "TXT"}, {"_smtp._tls", "TXT"}};
    long dns_timeout_ms = 5000;
};

struct Site
{
    uint32_t rank = 0;
    std::string domain;
};

int64_t unixMicros()
{
    return std::chrono::duration_cast<std::chrono::microseconds>(std::chrono::system_clock::now().time_since_epoch()).count();
}

// ---- RowBinary ----------------------------------------------------------------------------

void putVarUInt(std::string & out, uint64_t x)
{
    while (x >= 0x80)
    {
        out.push_back(static_cast<char>(x | 0x80));
        x >>= 7;
    }
    out.push_back(static_cast<char>(x));
}

void putString(std::string & out, const std::string & s)
{
    putVarUInt(out, s.size());
    out.append(s);
}

template <typename T>
void putFixed(std::string & out, T x)
{
    char buf[sizeof(T)];
    std::memcpy(buf, &x, sizeof(T));   // little-endian hosts only (x86_64, aarch64)
    out.append(buf, sizeof(T));
}

// Days since 1970-01-01 of a YYYY-MM-DD, the RowBinary form of Date.
uint16_t daysSinceEpoch(const std::string & ymd)
{
    std::tm tm{};
    if (!strptime(ymd.c_str(), "%Y-%m-%d", &tm))
    {
        std::cerr << "bad --date: " << ymd << "\n";
        std::exit(2);
    }
    return static_cast<uint16_t>(timegm(&tm) / 86400);
}

std::string todayUtc()
{
    std::time_t t = std::time(nullptr);
    std::tm tm{};
    gmtime_r(&t, &tm);
    char buf[16];
    std::strftime(buf, sizeof(buf), "%Y-%m-%d", &tm);
    return buf;
}

// ---- Output, shared by the threads ---------------------------------------------------------

class Output
{
public:
    void write(const std::string & rows)
    {
        std::lock_guard lock(mutex);
        if (std::fwrite(rows.data(), 1, rows.size(), stdout) != rows.size())
        {
            std::perror("write");
            std::exit(1);
        }
    }
    void flush()
    {
        std::lock_guard lock(mutex);
        std::fflush(stdout);
    }

private:
    std::mutex mutex;
};

// ---- Transfers -------------------------------------------------------------------------------

// What CURLOPT_PRIVATE points at: a site's fetch or one of its DNS questions.
struct Handle
{
    enum class Kind { Site, Dns } kind;
    explicit Handle(Kind k) : kind(k) {}
};

struct Transfer;
using LiveSites = std::unordered_map<uint64_t, Transfer *>;

struct DnsQuery : Handle
{
    DnsQuery() : Handle(Kind::Dns) {}
    Transfer * owner = nullptr;
    std::string name;
    std::string type;
    std::string body;
    int64_t start_us = 0;   // since the site started
};

// A site: its fetch, and the row it becomes once the fetch and its DNS questions are all done.
struct Transfer : Handle
{
    Transfer() : Handle(Kind::Site) {}

    const Site * site = nullptr;
    uint64_t serial = 0;           // the key TLS callbacks find it by, see TlsKey
    LiveSites * live = nullptr;    // its worker's sites in flight
    bool tls_details = false;      // hook every TLS connection, see hookTls
    bool request_ocsp = true;
    CURL * easy = nullptr;         // null once the fetch is done
    std::string log;
    std::string content;
    char error[CURL_ERROR_SIZE] = {};

    std::chrono::steady_clock::time_point started;
    int64_t started_at_us = 0;     // wall clock, for the metadata
    std::vector<uint32_t> line_us; // one per line of `log`

    std::string transfer_json;     // what libcurl says once the fetch is done
    // A JSON object per TLS connection the fetch made, with when its handshake started.
    std::vector<std::pair<uint32_t, std::string>> tls;
    std::vector<std::string> dns;  // a JSON object per DNS question
    size_t dns_pending = 0;
    bool fetched = false;

    // The state of the tool's trace callback, which it keeps in statics - per process, and so
    // per site when every site was its own process.
    bool newline_pending = false;   // the last write did not end a line
    bool traced_data = false;       // a "[N bytes data]" line stands for the current run of data
    bool dropping_pool_shutdown = false;

    uint32_t sinceStart() const
    {
        auto us = std::chrono::duration_cast<std::chrono::microseconds>(std::chrono::steady_clock::now() - started).count();
        return static_cast<uint32_t>(std::clamp<int64_t>(us, 0, UINT32_MAX));
    }
};

// The tool's prefixes, in curl_infotype order (TEXT, HEADER_IN, HEADER_OUT, DATA_IN, DATA_OUT,
// SSL_DATA_IN, SSL_DATA_OUT).
const char * const infotype_prefix[] = {"* ", "< ", "> ", "{ ", "} ", "{ ", "} "};

// A new line of the log: its prefix, and when it was written.
void beginLine(Transfer & t, curl_infotype type)
{
    t.log.append(infotype_prefix[type]);
    t.line_us.push_back(t.sinceStart());
}

void hookTls(Transfer & t);

// src/tool_cb_dbg.c of curl, tracetype TRACE_PLAIN, without timestamps or transfer ids (those go
// to log_line_us instead).
int debugCallback(CURL * handle, curl_infotype type, char * data, size_t size, void * userp)
{
    auto & t = *static_cast<Transfer *>(userp);
    // Only the site's own transfer. libcurl runs a DoH lookup as transfers of its own, which
    // inherit this callback; libcurl 8.18 keeps them quiet unless DoH tracing is on, but should
    // one write here, Cloudflare's connection and certificate would read as the site's.
    if (handle != t.easy)
        return 0;
    std::string & out = t.log;
    if (type > CURLINFO_SSL_DATA_OUT)
        return 0;
    switch (type)
    {
        case CURLINFO_HEADER_OUT:
            if (size > 0)
            {
                // A request header block arrives whole; each line gets the prefix.
                size_t start = 0;
                size_t i = 0;
                for (; i < size - 1; ++i)
                {
                    if (data[i] == '\n')
                    {
                        if (!t.newline_pending)
                            beginLine(t, type);
                        out.append(data + start, i - start + 1);
                        start = i + 1;
                        t.newline_pending = false;
                    }
                }
                if (!t.newline_pending)
                    beginLine(t, type);
                out.append(data + start, i - start + 1);
            }
            t.newline_pending = size && data[size - 1] != '\n';
            t.traced_data = false;
            break;
        case CURLINFO_TEXT:
            // The connection cache is shared by all the transfers of a thread, and when it is
            // full, closing the oldest is reported into whichever transfer happens to be adding
            // one - another site's connection, in this site's log. With a process per site that
            // never happened, so these two lines are dropped and nothing else is.
            if (!t.newline_pending)
            {
                std::string_view text(data, size);
                if (text.starts_with("Connection pool is full, closing the oldest"))
                {
                    t.dropping_pool_shutdown = true;
                    return 0;
                }
                if (t.dropping_pool_shutdown && text.starts_with("shutting down connection #"))
                {
                    t.dropping_pool_shutdown = false;
                    return 0;
                }
                t.dropping_pool_shutdown = false;
                if (t.tls_details && text.starts_with("ALPN: curl offers"))
                    hookTls(t);
            }
            [[fallthrough]];
        case CURLINFO_HEADER_IN:
            if (!t.newline_pending)
                beginLine(t, type);
            out.append(data, size);
            t.newline_pending = size && data[size - 1] != '\n';
            t.traced_data = false;
            break;
        case CURLINFO_DATA_OUT:
        case CURLINFO_DATA_IN:
        case CURLINFO_SSL_DATA_IN:
        case CURLINFO_SSL_DATA_OUT:
            // Data is not shown, only that some came; consecutive pieces are one line, the size
            // of the first. (The tool prints this only when stderr is not a terminal, as it never
            // was under the crawl.)
            if (!t.traced_data)
            {
                if (!t.newline_pending)
                    beginLine(t, type);
                out.append("[" + std::to_string(size) + " bytes data]\n");
                t.newline_pending = false;
                t.traced_data = true;
            }
            break;
        default:
            break;
    }
    return 0;
}

size_t writeCallback(char * data, size_t size, size_t nmemb, void * userp)
{
    auto & t = *static_cast<Transfer *>(userp);
    t.content.append(data, size * nmemb);
    return size * nmemb;
}

size_t dnsWriteCallback(char * data, size_t size, size_t nmemb, void * userp)
{
    auto & q = *static_cast<DnsQuery *>(userp);
    if (q.body.size() + size * nmemb > (1 << 20))
        return 0;   // no DNS answer is a megabyte; abort rather than buffer whatever this is
    q.body.append(data, size * nmemb);
    return size * nmemb;
}

// ---- TLS details, from OpenSSL's callbacks -----------------------------------------------------

// Each TLS connection of the site gets OpenSSL's info callback before its ClientHello (hookTls),
// which sees the handshake finish (or a fatal alert end it) with the SSL object at hand - for
// every connection of the site, redirects included, and with the chain even when verification
// fails, which is when it is most interesting. libcurl verifies after the handshake, so a bad
// certificate still completes one.
//
// A connection can outlive its site in the multi handle's connection cache, and its SSL still
// call back (a close_notify alert, a late session ticket). So nothing holds a pointer to the
// Transfer: the callbacks carry the worker's map and the site's serial, and a site that is gone
// is simply not found.
struct TlsKey
{
    LiveSites * live = nullptr;
    uint64_t serial = 0;
};

struct TlsState
{
    TlsKey key;
    uint32_t start_us = 0;
    std::vector<metadata::Alert> alerts;
    std::vector<metadata::ReceivedExtension> extensions;
    bool recorded = false;
};

int ssl_index = -1;
bool tls_with_der = true;

void freeTlsState(void *, void * ptr, CRYPTO_EX_DATA *, int, long, void *) { delete static_cast<TlsState *>(ptr); }

Transfer * findSite(const TlsKey & key)
{
    auto it = key.live->find(key.serial);
    return it == key.live->end() ? nullptr : it->second;
}

void extensionCallback(SSL *, int client_server, int type, const unsigned char *, int len, void * arg)
{
    // OpenSSL reports the extensions it parses; a client parses only what the server sent.
    if (client_server == 1 && arg)
        static_cast<TlsState *>(arg)->extensions.push_back({type, len});
}

void recordConnection(SSL * ssl, TlsState & st, bool complete)
{
    st.recorded = true;
    Transfer * t = findSite(st.key);
    if (!t)
        return;
    metadata::Json j;
    j.beginObject();
    j.field("start_us", static_cast<int64_t>(st.start_us)).field("end_us", static_cast<int64_t>(t->sinceStart()));
    metadata::tlsConnection(j, ssl, complete, st.alerts, st.extensions, tls_with_der);
    j.endObject();
    t->tls.push_back({st.start_us, std::move(j.out)});
}

// A connection as the log reports it: "* Established connection to host (1.2.3.4 port 443) from
// 10.0.0.1 port 5678 " (libcurl 8.18), or "* Connected to host (1.2.3.4) port 443" (older).
struct Endpoint
{
    std::string ip;
    long port = 0;
    std::string local_ip;
    long local_port = 0;
};

// "*   Trying 1.2.3.4:443..." or "*   Trying [2001:db8::1]:443...": an attempt, not a connection.
bool parseTryingLine(std::string_view line, Endpoint & e)
{
    constexpr std::string_view prefix = "*   Trying ";
    if (!line.starts_with(prefix) || !line.ends_with("..."))
        return false;
    std::string_view addr = line.substr(prefix.size(), line.size() - prefix.size() - 3);
    size_t colon = addr.rfind(':');
    if (colon == std::string_view::npos)
        return false;
    std::string_view host = addr.substr(0, colon);
    if (host.size() >= 2 && host.front() == '[' && host.back() == ']')
        host = host.substr(1, host.size() - 2);
    e.ip = std::string(host);
    e.port = std::atol(std::string(addr.substr(colon + 1)).c_str());
    return true;
}

bool parseConnectedLine(std::string_view line, Endpoint & e)
{
    if (!line.starts_with("* Established connection to ") && !line.starts_with("* Connected to "))
        return false;
    size_t open = line.rfind(" (");
    size_t close = open == std::string_view::npos ? std::string_view::npos : line.find(')', open);
    if (close == std::string_view::npos)
        return false;
    std::string_view inside = line.substr(open + 2, close - open - 2);   // "1.2.3.4 port 443" or "1.2.3.4"
    std::string_view rest = line.substr(close + 1);
    size_t sp = inside.find(" port ");
    e.ip = std::string(inside.substr(0, sp));
    if (sp != std::string_view::npos)
        e.port = std::atol(std::string(inside.substr(sp + 6)).c_str());
    else if (rest.starts_with(" port "))
        e.port = std::atol(std::string(rest.substr(6)).c_str());
    size_t from = rest.find(" from ");
    if (from != std::string_view::npos)
    {
        size_t lport = rest.find(" port ", from + 6);
        e.local_ip = std::string(rest.substr(from + 6, lport == std::string_view::npos ? std::string_view::npos : lport - from - 6));
        if (lport != std::string_view::npos)
            e.local_port = std::atol(std::string(rest.substr(lport + 6)).c_str());
    }
    return true;
}

void infoCallback(const SSL * const_ssl, int where, int ret)
{
    SSL * ssl = const_cast<SSL *>(const_ssl);
    auto * st = static_cast<TlsState *>(SSL_get_ex_data(ssl, ssl_index));
    if (!st || st->recorded)
        return;
    if (where & SSL_CB_HANDSHAKE_START)
    {
        if (Transfer * t = findSite(st->key))
            st->start_us = t->sinceStart();
    }
    if (where & SSL_CB_ALERT)
    {
        metadata::Alert a{(where & SSL_CB_READ) != 0, (ret >> 8) & 0xff, ret & 0xff};
        st->alerts.push_back(a);
        if (a.level == SSL3_AL_FATAL)
            recordConnection(ssl, *st, false);
    }
    else if (where & SSL_CB_HANDSHAKE_DONE)
        recordConnection(ssl, *st, true);
}

// A new TLS connection of the site, before its ClientHello: watch the handshake, and ask for what
// the server would not send unasked. Called from the debug callback, when libcurl reports the ALPN
// it offers - it has created the connection's SSL object by then and not yet sent a byte of TLS.
//
// Not CURLOPT_SSL_CTX_FUNCTION, which would be the documented hook: with it set, libcurl loads the
// CA store before the ClientHello rather than while waiting for the ServerHello, and the "SSL
// Trust Anchors" lines of the log move - 31 of 40 transcripts no longer matched the curl tool's.
void hookTls(Transfer & t)
{
    struct curl_tlssessioninfo * info = nullptr;
    if (curl_easy_getinfo(t.easy, CURLINFO_TLS_SSL_PTR, &info) != CURLE_OK || !info
        || info->backend != CURLSSLBACKEND_OPENSSL || !info->internals)
        return;
    SSL * ssl = static_cast<SSL *>(info->internals);
    if (SSL_get_ex_data(ssl, ssl_index))
        return;
    auto * st = new TlsState;
    st->key = {t.live, t.serial};
    st->start_us = t.sinceStart();
    SSL_set_ex_data(ssl, ssl_index, st);   // freed with the SSL, see freeTlsState
    SSL_set_info_callback(ssl, infoCallback);
    SSL_set_tlsext_debug_callback(ssl, extensionCallback);
    SSL_set_tlsext_debug_arg(ssl, st);
    if (t.request_ocsp)
    {
        // A stapled OCSP response, and SCTs in the TLS extension. Permissive: CT validation never
        // fails a handshake; the SCTs are only collected.
        SSL_set_tlsext_status_type(ssl, TLSEXT_STATUSTYPE_ocsp);
        SSL_enable_ct(ssl, SSL_CT_VALIDATION_PERMISSIVE);
    }
}

// ---- Sites started per second, across all threads ------------------------------------------

// THE RESOLVER IS THE LIMIT, NOT THE SLOTS - with the system resolver, that is; with DoH (the
// default) no limit showed up at 4,000 in flight, and the cap is for politeness only. Each site
// costs two to four DNS queries (A and AAAA, again after a redirect to another host), and the
// resolver a host is given has a budget of its own: on EC2 the VPC resolver drops what an
// interface asks beyond ~1,024 packets a second. On 2026-12-04, 5,000 sites at 4,000 in flight
// lost 3,339 of them to "Resolving timed out" - failures of this machine, not of the sites. So
// the rate of new sites is capped (a token bucket) separately from the transfers in flight,
// which slow servers are free to fill.
class RateLimiter
{
public:
    explicit RateLimiter(double per_second_) : per_second(per_second_), tokens(std::min(per_second_, 1.0)) {}

    bool tryAcquire()
    {
        if (per_second <= 0)
            return true;
        std::lock_guard lock(mutex);
        auto now = std::chrono::steady_clock::now();
        tokens = std::min(per_second, tokens + std::chrono::duration<double>(now - last).count() * per_second);
        last = now;
        if (tokens < 1)
            return false;
        tokens -= 1;
        return true;
    }

private:
    const double per_second;
    double tokens;
    std::chrono::steady_clock::time_point last = std::chrono::steady_clock::now();
    std::mutex mutex;
};

// ---- What libcurl reports about a finished fetch ---------------------------------------------

std::string transferInfo(CURL * e, CURLcode result, const char * error)
{
    metadata::Json j;
    j.beginObject();
    j.field("curl_code", static_cast<int64_t>(result));
    if (result != CURLE_OK)
        j.field("curl_error", error && error[0] ? error : curl_easy_strerror(result));
    auto off = [&](const char * k, CURLINFO i) { curl_off_t v = 0; curl_easy_getinfo(e, i, &v); j.field(k, static_cast<int64_t>(v)); };
    auto lng = [&](const char * k, CURLINFO i) { long v = 0; curl_easy_getinfo(e, i, &v); j.field(k, static_cast<int64_t>(v)); };
    auto str = [&](const char * k, CURLINFO i) { char * v = nullptr; curl_easy_getinfo(e, i, &v); j.key(k).value(v); };
    str("effective_url", CURLINFO_EFFECTIVE_URL);
    str("effective_method", CURLINFO_EFFECTIVE_METHOD);
    str("scheme", CURLINFO_SCHEME);
    lng("response_code", CURLINFO_RESPONSE_CODE);
    lng("http_version", CURLINFO_HTTP_VERSION);
    str("content_type", CURLINFO_CONTENT_TYPE);
    str("redirect_url", CURLINFO_REDIRECT_URL);   // where a redirect beyond --max-redirs would go
    lng("redirect_count", CURLINFO_REDIRECT_COUNT);
    lng("num_connects", CURLINFO_NUM_CONNECTS);
    off("conn_id", CURLINFO_CONN_ID);
    str("primary_ip", CURLINFO_PRIMARY_IP);
    lng("primary_port", CURLINFO_PRIMARY_PORT);
    str("local_ip", CURLINFO_LOCAL_IP);
    lng("local_port", CURLINFO_LOCAL_PORT);
    lng("os_errno", CURLINFO_OS_ERRNO);
    lng("ssl_verify_result", CURLINFO_SSL_VERIFYRESULT);
    // The body as it came over the wire (before content decoding) and its headers, both of the
    // last response; the decoded body is `content`.
    off("size_download", CURLINFO_SIZE_DOWNLOAD_T);
    off("content_length", CURLINFO_CONTENT_LENGTH_DOWNLOAD_T);
    lng("header_size", CURLINFO_HEADER_SIZE);
    lng("request_size", CURLINFO_REQUEST_SIZE);
    off("filetime", CURLINFO_FILETIME_T);   // Last-Modified as seconds since the epoch, -1 if none
    off("retry_after", CURLINFO_RETRY_AFTER);
    off("earlydata_sent", CURLINFO_EARLYDATA_SENT_T);
    // libcurl's timings, in µs from the start. They describe the last request only (after a
    // redirect, its own lookup, connect and handshake), summed with the redirects' time in
    // total_us; log_line_us times every hop.
    j.key("times_us").beginObject();
    off("queue", CURLINFO_QUEUE_TIME_T);
    off("namelookup", CURLINFO_NAMELOOKUP_TIME_T);
    off("connect", CURLINFO_CONNECT_TIME_T);
    off("appconnect", CURLINFO_APPCONNECT_TIME_T);
    off("pretransfer", CURLINFO_PRETRANSFER_TIME_T);
    off("posttransfer", CURLINFO_POSTTRANSFER_TIME_T);
    off("starttransfer", CURLINFO_STARTTRANSFER_TIME_T);
    off("redirect", CURLINFO_REDIRECT_TIME_T);
    off("total", CURLINFO_TOTAL_TIME_T);
    j.endObject();
    j.endObject();
    return std::move(j.out);
}

// ---- A worker: one multi handle, up to `parallel` sites --------------------------------------

class Worker
{
public:
    Worker(const Options & options_, const std::vector<Site> & sites_, std::atomic<size_t> & next_,
           Output & output_, uint16_t date_, RateLimiter & limiter_)
        : options(options_), sites(sites_), next(next_), output(output_), date(date_), limiter(limiter_)
    {
        multi = curl_multi_init();
        // A connection is rarely reused across sites, but a full cache changes the log: the
        // connection a redirect leaves behind is closed instead of "left intact", and a process
        // per site never ran out of room. So there is room for two per site in flight, and for
        // the DNS questions' connections to the DoH server.
        curl_multi_setopt(multi, CURLMOPT_MAXCONNECTS, static_cast<long>(options.parallel * 2 + 32));
        header_list = curl_slist_append(nullptr, ("User-Agent: " + options.user_agent).c_str());
        dns_header_list = curl_slist_append(nullptr, "Accept: application/dns-json");
    }

    ~Worker()
    {
        curl_multi_cleanup(multi);   // before `live` goes: closing connections calls back into TLS
        curl_slist_free_all(header_list);
        curl_slist_free_all(dns_header_list);
    }

    void run()
    {
        while (true)
        {
            Start s = Start::Started;
            while (active < options.parallel && (s = start()) == Start::Started)
                ;
            if (active == 0 && s == Start::Exhausted)
                break;

            int running = 0;
            curl_multi_perform(multi, &running);
            int queued = 0;
            while (CURLMsg * msg = curl_multi_info_read(multi, &queued))
                if (msg->msg == CURLMSG_DONE)
                    finish(msg->easy_handle, msg->data.result);

            if (rows.size() >= (1 << 20))
            {
                output.write(rows);
                rows.clear();
            }
            // Short when waiting for a token, so the rate is kept; otherwise until something happens.
            curl_multi_poll(multi, nullptr, 0, s == Start::Limited ? 5 : 100, nullptr);
        }
        if (!rows.empty())
            output.write(rows);
    }

    std::atomic<size_t> done{0};
    std::atomic<size_t> failed{0};
    std::atomic<size_t> bytes{0};
    std::atomic<size_t> in_flight{0};

private:
    enum class Start { Started, Limited, Exhausted };

    Start start()
    {
        if (next.load() >= sites.size())
            return Start::Exhausted;
        if (!limiter.tryAcquire())
            return Start::Limited;
        size_t i = next.fetch_add(1);
        if (i >= sites.size())
            return Start::Exhausted;

        auto t = std::make_unique<Transfer>();
        t->site = &sites[i];
        t->serial = ++serial;
        t->started = std::chrono::steady_clock::now();
        t->started_at_us = unixMicros();
        t->live = &live;
        t->tls_details = !options.legacy_format && options.tls_details;
        t->request_ocsp = options.request_ocsp;
        CURL * easy = curl_easy_init();
        t->easy = easy;
        std::string url = "http://" + sites[i].domain + "/";

        // What `curl -v -s -S --compressed --max-redirs 10 --max-time 10 -H 'User-Agent: ...' -L
        // http://<domain>` sets, as `curl --libcurl` lists it for that command line.
        curl_easy_setopt(easy, CURLOPT_URL, url.c_str());
        curl_easy_setopt(easy, CURLOPT_HTTPHEADER, header_list);
        curl_easy_setopt(easy, CURLOPT_FOLLOWLOCATION, 1L);
        curl_easy_setopt(easy, CURLOPT_MAXREDIRS, options.max_redirs);
        curl_easy_setopt(easy, CURLOPT_TIMEOUT_MS, options.timeout_ms);
        if (options.connect_timeout_ms)
            curl_easy_setopt(easy, CURLOPT_CONNECTTIMEOUT_MS, options.connect_timeout_ms);
        curl_easy_setopt(easy, CURLOPT_ACCEPT_ENCODING, "");   // --compressed: all it can decode
        curl_easy_setopt(easy, CURLOPT_HTTP_VERSION, static_cast<long>(CURL_HTTP_VERSION_2TLS));
        curl_easy_setopt(easy, CURLOPT_TCP_KEEPALIVE, 1L);
        curl_easy_setopt(easy, CURLOPT_NOPROGRESS, 1L);
        curl_easy_setopt(easy, CURLOPT_NOSIGNAL, 1L);
        curl_easy_setopt(easy, CURLOPT_IPRESOLVE, options.ip_resolve);
        if (!options.doh_url.empty())
            curl_easy_setopt(easy, CURLOPT_DOH_URL, options.doh_url.c_str());
        if (options.max_body)
            curl_easy_setopt(easy, CURLOPT_MAXFILESIZE_LARGE, options.max_body);
        curl_easy_setopt(easy, CURLOPT_VERBOSE, 1L);
        curl_easy_setopt(easy, CURLOPT_DEBUGFUNCTION, debugCallback);
        curl_easy_setopt(easy, CURLOPT_DEBUGDATA, t.get());
        curl_easy_setopt(easy, CURLOPT_WRITEFUNCTION, writeCallback);
        curl_easy_setopt(easy, CURLOPT_WRITEDATA, t.get());
        curl_easy_setopt(easy, CURLOPT_ERRORBUFFER, t->error);
        curl_easy_setopt(easy, CURLOPT_PRIVATE, static_cast<Handle *>(t.get()));
        if (!options.legacy_format)
            curl_easy_setopt(easy, CURLOPT_FILETIME, 1L);
        curl_multi_add_handle(multi, easy);

        if (!options.legacy_format && !options.dns_json_url.empty())
            for (const auto & q : options.dns_questions)
                startDns(*t, q);

        live[t->serial] = t.get();
        t.release();
        ++active;
        in_flight = active;
        return Start::Started;
    }

    void startDns(Transfer & t, const DnsQuestion & question)
    {
        auto q = std::make_unique<DnsQuery>();
        q->owner = &t;
        q->name = question.prefix.empty() ? t.site->domain : question.prefix + "." + t.site->domain;
        q->type = question.type;
        q->start_us = t.sinceStart();
        CURL * e = curl_easy_init();
        char * name = curl_easy_escape(e, q->name.c_str(), static_cast<int>(q->name.size()));
        std::string url = options.dns_json_url + (options.dns_json_url.find('?') == std::string::npos ? "?" : "&")
            + "name=" + name + "&type=" + q->type;
        curl_free(name);
        curl_easy_setopt(e, CURLOPT_URL, url.c_str());
        curl_easy_setopt(e, CURLOPT_HTTPHEADER, dns_header_list);
        curl_easy_setopt(e, CURLOPT_HTTP_VERSION, static_cast<long>(CURL_HTTP_VERSION_2TLS));
        curl_easy_setopt(e, CURLOPT_PIPEWAIT, 1L);   // multiplex onto the server's one connection
        curl_easy_setopt(e, CURLOPT_TIMEOUT_MS, options.dns_timeout_ms);
        curl_easy_setopt(e, CURLOPT_NOSIGNAL, 1L);
        curl_easy_setopt(e, CURLOPT_WRITEFUNCTION, dnsWriteCallback);
        curl_easy_setopt(e, CURLOPT_WRITEDATA, q.get());
        curl_easy_setopt(e, CURLOPT_PRIVATE, static_cast<Handle *>(q.get()));
        curl_multi_add_handle(multi, e);
        q.release();
        ++t.dns_pending;
    }

    void finish(CURL * easy, CURLcode result)
    {
        Handle * h = nullptr;
        curl_easy_getinfo(easy, CURLINFO_PRIVATE, &h);
        if (h->kind == Handle::Kind::Dns)
            finishDns(easy, result, std::unique_ptr<DnsQuery>(static_cast<DnsQuery *>(h)));
        else
            finishFetch(easy, result, *static_cast<Transfer *>(h));
    }

    void finishDns(CURL * easy, CURLcode result, std::unique_ptr<DnsQuery> q)
    {
        Transfer & t = *q->owner;
        long http_code = 0;
        curl_easy_getinfo(easy, CURLINFO_RESPONSE_CODE, &http_code);
        curl_multi_remove_handle(multi, easy);
        curl_easy_cleanup(easy);

        metadata::Json j;
        j.beginObject();
        j.field("name", q->name).field("type", q->type);
        j.field("start_us", static_cast<int64_t>(q->start_us)).field("end_us", static_cast<int64_t>(t.sinceStart()));
        j.field("curl_code", static_cast<int64_t>(result)).field("http_code", static_cast<int64_t>(http_code));
        // The server's answer as it sent it - Status, the AD flag, Answer and Authority records in
        // presentation form, extended DNS errors - if it is a JSON object; else as a string.
        std::string_view body = q->body;
        while (!body.empty() && (body.back() == '\n' || body.back() == '\r' || body.back() == ' '))
            body.remove_suffix(1);
        bool object = result == CURLE_OK && http_code == 200 && body.size() >= 2 && body.front() == '{' && body.back() == '}'
            && std::none_of(body.begin(), body.end(), [](char c) { return static_cast<unsigned char>(c) < 0x20; });
        j.key("response");
        if (object)
            j.raw(body);
        else if (!body.empty())
            j.value(body);
        else
            j.null();
        j.endObject();
        t.dns.push_back(std::move(j.out));
        --t.dns_pending;
        if (t.fetched && t.dns_pending == 0)
            emit(t);
    }

    void finishFetch(CURL * easy, CURLcode result, Transfer & t)
    {
        if (!options.legacy_format)
            t.transfer_json = transferInfo(easy, result, t.error);
        // The site's connections may live on in the cache; none of their callbacks is the site's
        // business any more.
        live.erase(t.serial);
        curl_multi_remove_handle(multi, easy);
        curl_easy_cleanup(easy);
        t.easy = nullptr;
        t.fetched = true;

        if (result != CURLE_OK)
        {
            // The tool's last word on a failure (src/tool_operate.c), which the view reads as
            // curl_error and curl_error_code.
            if (t.newline_pending)
                t.log.push_back('\n');
            t.line_us.push_back(t.sinceStart());
            t.log += "curl: (" + std::to_string(result) + ") " + (t.error[0] ? t.error : curl_easy_strerror(result)) + "\n";
            ++failed;
        }
        if (t.dns_pending == 0)
            emit(t);
    }

    void emit(Transfer & t)
    {
        std::unique_ptr<Transfer> owned(&t);
        --active;
        in_flight = active;

        putFixed<uint16_t>(rows, date);
        putFixed<uint32_t>(rows, t.site->rank);
        putString(rows, t.site->domain);
        putString(rows, t.log);
        putString(rows, t.content);
        if (!options.legacy_format)
        {
            putVarUInt(rows, t.line_us.size());
            for (uint32_t us : t.line_us)
                putFixed<uint32_t>(rows, us);
            metadata::Json j;
            j.beginObject();
            j.field("format", static_cast<int64_t>(1));
            j.field("started_at_us", t.started_at_us);
            j.field("libcurl", curl_version_info(CURLVERSION_NOW)->version);
            j.key("ssl").value(curl_version_info(CURLVERSION_NOW)->ssl_version);
            j.key("doh");
            if (options.doh_url.empty())
                j.null();
            else
                j.value(options.doh_url);
            j.key("transfer").raw(t.transfer_json);
            // Each connection's addresses. libcurl connects through its own BIO, so the SSL has no
            // socket to ask, and the transfer's primary address is the previous hop's until the
            // connection is complete. The log reports a connection once its handshake is done:
            // the first such line after a handshake started is its connection. A handshake that
            // failed, or whose certificate failed verification, has none; for it the last attempt
            // before the handshake stands in, marked as such - with several addresses tried at
            // once (happy eyeballs) it may not be the one that answered.
            std::vector<std::pair<uint32_t, Endpoint>> endpoints, attempts;
            {
                size_t pos = 0;
                for (uint32_t us : t.line_us)
                {
                    size_t end = t.log.find('\n', pos);
                    std::string_view line(t.log.data() + pos, (end == std::string::npos ? t.log.size() : end) - pos);
                    Endpoint e;
                    if (parseConnectedLine(line, e))
                        endpoints.push_back({us, std::move(e)});
                    else if (parseTryingLine(line, e))
                        attempts.push_back({us, std::move(e)});
                    if (end == std::string::npos)
                        break;
                    pos = end + 1;
                }
            }
            j.key("tls").beginArray();
            size_t next_endpoint = 0;
            for (const auto & [start_us, c] : t.tls)
            {
                while (next_endpoint < endpoints.size() && endpoints[next_endpoint].first < start_us)
                    ++next_endpoint;
                std::string obj = "{";
                if (next_endpoint < endpoints.size() && std::count_if(t.tls.begin(), t.tls.end(), [&](const auto & o) { return o.first >= start_us && o.first <= endpoints[next_endpoint].first; }) == 1)
                {
                    const Endpoint & e = endpoints[next_endpoint++].second;
                    metadata::Json a;
                    a.beginObject().field("ip", e.ip).field("port", static_cast<int64_t>(e.port))
                        .field("local_ip", e.local_ip).field("local_port", static_cast<int64_t>(e.local_port)).endObject();
                    obj = a.out.substr(0, a.out.size() - 1) + ",";
                }
                else
                {
                    const Endpoint * last = nullptr;
                    for (const auto & [us, e] : attempts)
                        if (us <= start_us)
                            last = &e;
                    if (last)
                    {
                        metadata::Json a;
                        a.beginObject().field("ip", last->ip).field("port", static_cast<int64_t>(last->port))
                            .field("address_from", "trying").endObject();
                        obj = a.out.substr(0, a.out.size() - 1) + ",";
                    }
                }
                j.raw(obj + c.substr(1));
            }
            j.endArray();
            j.key("dns").beginArray();
            for (const auto & d : t.dns)
                j.raw(d);
            j.endArray();
            j.endObject();
            putString(rows, j.out);
        }
        bytes += t.content.size();
        ++done;
    }

    const Options & options;
    const std::vector<Site> & sites;
    std::atomic<size_t> & next;
    Output & output;
    uint16_t date;
    RateLimiter & limiter;
    CURLM * multi = nullptr;
    curl_slist * header_list = nullptr;
    curl_slist * dns_header_list = nullptr;
    LiveSites live;
    uint64_t serial = 0;
    size_t active = 0;
    std::string rows;
};

void usage()
{
    std::cerr <<
        "usage: minicrawl-crawler [options] < rank<TAB>domain lines > rows.RowBinary\n"
        "  --date YYYY-MM-DD        date column (default: today, UTC)\n"
        "  --threads N              event loops (default 8)\n"
        "  --parallel N             sites in flight per thread (default 200)\n"
        "  --timeout-ms N           total time per site, redirects included (default 10000)\n"
        "  --connect-timeout-ms N   (default: libcurl's)\n"
        "  --max-redirs N           (default 10)\n"
        "  --max-body-bytes N       abort a body larger than this, curl error 63 (default 0: no limit)\n"
        "  --ipv4 | --ipv6          resolve names to one family only (default: both)\n"
        "  --rate N                 start at most N sites a second, all threads together (default 0: no limit)\n"
        "  --doh URL                DNS-over-HTTPS server for the fetch (default https://1.1.1.1/dns-query)\n"
        "  --system-resolver        resolve the fetch's names with the system resolver instead\n"
        "  --user-agent STRING\n"
        "  --progress               a progress line on stderr every 10 s\n"
        "metadata (the log_line_us and metadata columns):\n"
        "  --legacy-format          write only the five old columns, and collect none of this\n"
        "  --dns-json URL           DoH server answering ?name=&type= in JSON (default https://1.1.1.1/dns-query)\n"
        "  --dns LIST               DNS questions, comma-separated TYPE or PREFIX:TYPE (default\n"
        "                           A,AAAA,NS,SOA,MX,TXT,CAA,HTTPS,_dmarc:TXT,_mta-sts:TXT,_smtp._tls:TXT)\n"
        "  --no-dns                 no DNS records\n"
        "  --no-tls-details         no TLS connections from OpenSSL\n"
        "  --no-certificate-der     certificates parsed only, without their DER\n"
        "  --no-ocsp-request        do not ask for a stapled OCSP response and SCTs\n";
}

std::vector<DnsQuestion> parseQuestions(const std::string & list)
{
    std::vector<DnsQuestion> out;
    size_t pos = 0;
    while (pos <= list.size())
    {
        size_t comma = list.find(',', pos);
        std::string item = list.substr(pos, comma == std::string::npos ? std::string::npos : comma - pos);
        if (!item.empty())
        {
            auto colon = item.rfind(':');
            if (colon == std::string::npos)
                out.push_back({"", item});
            else
                out.push_back({item.substr(0, colon), item.substr(colon + 1)});
        }
        if (comma == std::string::npos)
            break;
        pos = comma + 1;
    }
    return out;
}

} // namespace

int main(int argc, char ** argv)
{
    Options options;
    for (int i = 1; i < argc; ++i)
    {
        std::string a = argv[i];
        auto value = [&]() -> std::string
        {
            if (i + 1 >= argc)
            {
                usage();
                std::exit(2);
            }
            return argv[++i];
        };
        if (a == "--date") options.date = value();
        else if (a == "--threads") options.threads = std::stoul(value());
        else if (a == "--parallel") options.parallel = std::stoul(value());
        else if (a == "--timeout-ms") options.timeout_ms = std::stol(value());
        else if (a == "--connect-timeout-ms") options.connect_timeout_ms = std::stol(value());
        else if (a == "--max-redirs") options.max_redirs = std::stol(value());
        else if (a == "--max-body-bytes") options.max_body = std::stoll(value());
        else if (a == "--ipv4") options.ip_resolve = CURL_IPRESOLVE_V4;
        else if (a == "--ipv6") options.ip_resolve = CURL_IPRESOLVE_V6;
        else if (a == "--user-agent") options.user_agent = value();
        else if (a == "--rate") options.rate = std::stod(value());
        else if (a == "--doh") options.doh_url = value();
        else if (a == "--system-resolver") options.doh_url.clear();
        else if (a == "--progress") options.verbose_progress = true;
        else if (a == "--legacy-format") options.legacy_format = true;
        else if (a == "--dns-json") options.dns_json_url = value();
        else if (a == "--dns") options.dns_questions = parseQuestions(value());
        else if (a == "--no-dns") options.dns_json_url.clear();
        else if (a == "--no-tls-details") options.tls_details = false;
        else if (a == "--no-certificate-der") options.certificate_der = false;
        else if (a == "--no-ocsp-request") options.request_ocsp = false;
        else
        {
            usage();
            return 2;
        }
    }
    if (options.date.empty())
        options.date = todayUtc();
    options.threads = std::max<size_t>(1, options.threads);
    options.parallel = std::max<size_t>(1, options.parallel);
    if (options.dns_questions.empty())
        options.dns_json_url.clear();
    tls_with_der = options.certificate_der;

    std::vector<Site> sites;
    std::string line;
    std::ios::sync_with_stdio(false);
    while (std::getline(std::cin, line))
    {
        if (!line.empty() && line.back() == '\r')
            line.pop_back();
        if (line.empty())
            continue;
        Site s;
        auto tab = line.find('\t');
        if (tab == std::string::npos)
            s.domain = line;
        else
        {
            s.rank = static_cast<uint32_t>(std::stoul(line.substr(0, tab)));
            s.domain = line.substr(tab + 1);
        }
        sites.push_back(std::move(s));
    }

    if (curl_global_init(CURL_GLOBAL_ALL) != CURLE_OK)
    {
        std::cerr << "curl_global_init failed\n";
        return 1;
    }
    ssl_index = SSL_get_ex_new_index(0, nullptr, nullptr, nullptr, freeTlsState);
    const curl_version_info_data * v = curl_version_info(CURLVERSION_NOW);
    std::cerr << "minicrawl-crawler: libcurl " << v->version << ", " << (v->ssl_version ? v->ssl_version : "no TLS")
              << "; DNS " << (options.doh_url.empty() ? std::string("system resolver") : "DoH " + options.doh_url)
              << "; " << (options.legacy_format ? std::string("legacy format")
                          : "metadata: TLS " + std::string(options.tls_details ? "on" : "off") + ", "
                            + std::to_string(options.dns_json_url.empty() ? 0 : options.dns_questions.size()) + " DNS questions per site")
              << "; " << sites.size() << " sites, " << options.threads << " x " << options.parallel << " in flight\n";

    Output output;
    std::atomic<size_t> next{0};
    uint16_t date = daysSinceEpoch(options.date);
    RateLimiter limiter(options.rate);
    std::vector<std::unique_ptr<Worker>> workers;
    for (size_t i = 0; i < options.threads; ++i)
        workers.push_back(std::make_unique<Worker>(options, sites, next, output, date, limiter));

    auto started = std::chrono::steady_clock::now();
    std::atomic<bool> finished{false};
    std::thread progress([&]
    {
        while (!finished)
        {
            for (int i = 0; i < 100 && !finished; ++i)
                std::this_thread::sleep_for(std::chrono::milliseconds(100));
            if (!options.verbose_progress && !finished)
                continue;
            size_t done = 0, failed = 0, bytes = 0, in_flight = 0;
            for (auto & w : workers)
            {
                done += w->done;
                failed += w->failed;
                bytes += w->bytes;
                in_flight += w->in_flight;
            }
            double secs = std::chrono::duration<double>(std::chrono::steady_clock::now() - started).count();
            std::fprintf(stderr, "%zu/%zu done (%zu failed), %zu in flight, %.1f sites/s, %.1f MB of pages, %.0f s\n",
                         done, sites.size(), failed, in_flight, done / std::max(secs, 0.001), bytes / 1e6, secs);
        }
    });

    std::vector<std::thread> threads;
    for (auto & w : workers)
        threads.emplace_back([&w] { w->run(); });
    for (auto & t : threads)
        t.join();
    finished = true;
    progress.join();
    workers.clear();
    output.flush();
    curl_global_cleanup();
    return 0;
}

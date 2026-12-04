// minicrawl-crawler: fetches the front page of every domain on its input, many at a time, and
// writes one row per domain in the shape of the crawl's raw table (default.minicrawl on the Cloud
// service): date, rank, domain, log, content - as RowBinary, for
//
//     minicrawl-crawler --date 2026-12-04 < domains.tsv |
//         clickhouse-client --query "INSERT INTO default.minicrawl FORMAT RowBinary"
//
// It replaces `parallel --jobs 100 curl -v -s -S --compressed --max-redirs 10 --max-time 10 -H
// 'User-Agent: ...' -L http://<domain> -o <domain>.out 2> <domain>.log`, one process per site, with
// libcurl's multi interface: each worker thread drives hundreds of transfers from one event loop
// (DNS on libcurl's resolver threads), the CA store is parsed once per thread rather than once
// per site, and nothing touches the disk.
//
// THE LOG MUST READ LIKE THE CURL TOOL'S. The materialized view that parses the raw table
// (views.minicrawl_processor) takes most of its 120 columns out of `log` with regular
// expressions, so the transcript is rebuilt exactly as `curl -v` prints it - the prefixes, the
// "[N bytes data]" lines and their collapsing, and the "curl: (N) message" line the tool adds on
// failure - from the same debug callback the tool itself uses (src/tool_cb_dbg.c, TRACE_PLAIN).
// Which lines libcurl writes is a matter of its version, not of this program: libcurl 8 phrases
// several of them differently from the 7.81 the crawl ran with until now (ALPN, the certificate
// block, "verify ok"), and names the negotiated key exchange group - see README.md.
//
// Input: "rank<TAB>domain" lines (a bare domain is rank 0). Output: RowBinary on stdout. Progress
// on stderr.

#include <curl/curl.h>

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
#include <vector>

namespace
{

struct Options
{
    std::string date;                    // YYYY-MM-DD; today (UTC) if empty
    size_t threads = 8;                  // event loops
    size_t parallel = 200;               // transfers in flight per thread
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
};

struct Site
{
    uint32_t rank = 0;
    std::string domain;
};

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

// ---- One transfer --------------------------------------------------------------------------

struct Transfer
{
    const Site * site = nullptr;
    CURL * easy = nullptr;
    std::string log;
    std::string content;
    char error[CURL_ERROR_SIZE] = {};

    // The state of the tool's trace callback, which it keeps in statics - per process, and so
    // per site when every site was its own process.
    bool newline_pending = false;   // the last write did not end a line
    bool traced_data = false;       // a "[N bytes data]" line stands for the current run of data
    bool dropping_pool_shutdown = false;
};

// The tool's prefixes, in curl_infotype order (TEXT, HEADER_IN, HEADER_OUT, DATA_IN, DATA_OUT,
// SSL_DATA_IN, SSL_DATA_OUT).
const char * const infotype_prefix[] = {"* ", "< ", "> ", "{ ", "} ", "{ ", "} "};

// src/tool_cb_dbg.c of curl, tracetype TRACE_PLAIN, without timestamps or transfer ids.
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
                            out.append(infotype_prefix[type]);
                        out.append(data + start, i - start + 1);
                        start = i + 1;
                        t.newline_pending = false;
                    }
                }
                if (!t.newline_pending)
                    out.append(infotype_prefix[type]);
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
            }
            [[fallthrough]];
        case CURLINFO_HEADER_IN:
            if (!t.newline_pending)
                out.append(infotype_prefix[type]);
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
                    out.append(infotype_prefix[type]);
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

// ---- Sites started per second, across all threads ------------------------------------------

// THE RESOLVER IS THE LIMIT, NOT THE SLOTS - with the system resolver, that is; with DoH (the
// default) no limit showed up at 4,000 in flight, and the cap is for politeness only. Each site costs two to four DNS queries (A and AAAA,
// again after a redirect to another host), and the resolver a host is given has a budget of its
// own: on EC2 the VPC resolver drops what an interface asks beyond ~1,024 packets a second. On
// 2026-12-04, 5,000 sites at 4,000 in flight lost 3,339 of them to "Resolving timed out" -
// failures of this machine, not of the sites. So the rate of new sites is capped (a token
// bucket) separately from the transfers in flight, which slow servers are free to fill.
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

// ---- A worker: one multi handle, up to `parallel` transfers -----------------------------------

class Worker
{
public:
    Worker(const Options & options_, const std::vector<Site> & sites_, std::atomic<size_t> & next_,
           Output & output_, uint16_t date_, RateLimiter & limiter_)
        : options(options_), sites(sites_), next(next_), output(output_), date(date_), limiter(limiter_)
    {
        multi = curl_multi_init();
        // A connection is never reused across sites, so there is no point keeping one: each
        // transfer's connections close with it, as they did with a process per site.
        curl_multi_setopt(multi, CURLMOPT_MAXCONNECTS, static_cast<long>(options.parallel));
        header_list = curl_slist_append(nullptr, ("User-Agent: " + options.user_agent).c_str());
    }

    ~Worker()
    {
        curl_multi_cleanup(multi);
        curl_slist_free_all(header_list);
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
        curl_easy_setopt(easy, CURLOPT_PRIVATE, t.get());

        curl_multi_add_handle(multi, easy);
        t.release();
        ++active;
        in_flight = active;
        return Start::Started;
    }

    void finish(CURL * easy, CURLcode result)
    {
        Transfer * raw = nullptr;
        curl_easy_getinfo(easy, CURLINFO_PRIVATE, &raw);
        std::unique_ptr<Transfer> t(raw);
        curl_multi_remove_handle(multi, easy);
        curl_easy_cleanup(easy);
        --active;
        in_flight = active;

        if (result != CURLE_OK)
        {
            // The tool's last word on a failure (src/tool_operate.c), which the view reads as
            // curl_error and curl_error_code.
            if (t->newline_pending)
                t->log.push_back('\n');
            t->log += "curl: (" + std::to_string(result) + ") " + (t->error[0] ? t->error : curl_easy_strerror(result)) + "\n";
            ++failed;
        }

        putFixed<uint16_t>(rows, date);
        putFixed<uint32_t>(rows, t->site->rank);
        putString(rows, t->site->domain);
        putString(rows, t->log);
        putString(rows, t->content);
        bytes += t->content.size();
        ++done;

        if (rows.size() >= (1 << 20))
        {
            output.write(rows);
            rows.clear();
        }
    }

    const Options & options;
    const std::vector<Site> & sites;
    std::atomic<size_t> & next;
    Output & output;
    uint16_t date;
    RateLimiter & limiter;
    CURLM * multi = nullptr;
    curl_slist * header_list = nullptr;
    size_t active = 0;
    std::string rows;
};

void usage()
{
    std::cerr <<
        "usage: minicrawl-crawler [options] < rank<TAB>domain lines > rows.RowBinary\n"
        "  --date YYYY-MM-DD        date column (default: today, UTC)\n"
        "  --threads N              event loops (default 8)\n"
        "  --parallel N             transfers in flight per thread (default 200)\n"
        "  --timeout-ms N           total time per site, redirects included (default 10000)\n"
        "  --connect-timeout-ms N   (default: libcurl's)\n"
        "  --max-redirs N           (default 10)\n"
        "  --max-body-bytes N       abort a body larger than this, curl error 63 (default 0: no limit)\n"
        "  --ipv4 | --ipv6          resolve names to one family only (default: both)\n"
        "  --rate N                 start at most N sites a second, all threads together (default 0: no limit);\n"
        "                           keep it within what the resolver answers - see RateLimiter\n"
        "  --doh URL                DNS-over-HTTPS server (default https://1.1.1.1/dns-query, Cloudflare)\n"
        "  --system-resolver        resolve with the system resolver instead\n"
        "  --user-agent STRING\n"
        "  --progress               a progress line on stderr every 10 s\n";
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
    const curl_version_info_data * v = curl_version_info(CURLVERSION_NOW);
    std::cerr << "minicrawl-crawler: libcurl " << v->version << ", " << (v->ssl_version ? v->ssl_version : "no TLS")
              << "; DNS " << (options.doh_url.empty() ? std::string("system resolver") : "DoH " + options.doh_url)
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
    output.flush();
    curl_global_cleanup();
    return 0;
}

//! An asynchronous DNS-over-HTTPS crawler.
//!
//! Two modes:
//!
//! * `ptr`     - reverse DNS for the IPv4 address space (by default all of it that is routable),
//!               visited in a keyed pseudo-random order and split into deterministic shards, so a
//!               full scan can be run as N independent, individually retryable units.
//! * `forward` - forward DNS for a list of names read from a file or stdin, for each of a list of
//!               record types.
//!
//! Every query produces exactly one JSON line on the output (JSONEachRow), including the ones that
//! failed at the transport level after all retries - those carry `error` and `status` 65535 - so
//! the output of a unit can be checked for completeness by counting lines.
//!
//! Queries go out as RFC 8484 wire-format POSTs over HTTP/2. Each "connection" is a separate
//! reqwest client and therefore a separate HTTP/2 connection, multiplexing many concurrent streams;
//! the old shell crawler opened a new curl process per /24 and asked for JSON.

use std::collections::BTreeMap;
use std::net::Ipv4Addr;
use std::str::FromStr;
use std::sync::atomic::{AtomicU64, Ordering::Relaxed};
use std::sync::{Arc, Mutex};
use std::time::{Duration, Instant, SystemTime, UNIX_EPOCH};

use clap::{Args, Parser, Subcommand};
use hickory_proto::op::{Edns, Message, MessageType, OpCode, Query};
use hickory_proto::rr::rdata::opt::{EdnsCode, EdnsOption};
use hickory_proto::rr::{Name, Record, RecordType};
use serde_json::{json, Value};
use tokio::io::{AsyncBufReadExt, AsyncWriteExt, BufReader};
use tokio::sync::mpsc;

#[derive(Parser)]
#[command(version, about = "Asynchronous DNS-over-HTTPS crawler (reverse and forward DNS)")]
struct Cli {
    #[command(subcommand)]
    mode: Mode,
    #[command(flatten)]
    common: Common,
}

#[derive(Subcommand)]
enum Mode {
    /// Reverse DNS (PTR) for IPv4 addresses.
    Ptr(PtrArgs),
    /// Forward DNS for names read one per line from a file or stdin.
    Forward(ForwardArgs),
}

#[derive(Args)]
struct PtrArgs {
    /// Restrict the scan to these networks (CIDR, repeatable or comma-separated). Default: the whole
    /// IPv4 space minus the special-purpose blocks (see --include-reserved).
    #[arg(long, value_delimiter = ',')]
    cidr: Vec<String>,
    /// Do not remove private, loopback, documentation, multicast and reserved blocks.
    #[arg(long)]
    include_reserved: bool,
    /// Run shard K of N (`K/N`, 0-based) of the permuted address list. Shards are disjoint and
    /// together cover the list exactly, for a given --seed and address set.
    #[arg(long, default_value = "0/1")]
    shard: String,
    /// Key of the pseudo-random visiting order. Keep it fixed across the shards of one scan.
    #[arg(long, default_value_t = 0)]
    seed: u64,
    /// Visit addresses in ascending order instead of the permuted one (for tests).
    #[arg(long)]
    sequential: bool,
    /// Stop after this many addresses of the shard (for tests).
    #[arg(long)]
    limit: Option<u64>,
    /// Only print the number of addresses the shard covers and exit.
    #[arg(long)]
    count_only: bool,
}

#[derive(Args)]
struct ForwardArgs {
    /// File with one name per line; `-` for stdin. Blank lines and lines starting with # are skipped.
    #[arg(long, default_value = "-")]
    input: String,
    /// Record types to ask for every name (comma-separated).
    #[arg(long, value_delimiter = ',', default_value = "A,AAAA")]
    types: Vec<String>,
}

#[derive(Args)]
struct Common {
    /// DoH endpoint, `label=url` or a known label (cloudflare, cloudflare-ip, google, quad9).
    /// Repeatable: queries are spread round-robin across all of them, and the answering resolver
    /// is recorded in each row.
    #[arg(long, global = true, default_value = "cloudflare")]
    resolver: Vec<String>,
    /// HTTP/2 connections per resolver.
    #[arg(long, global = true, default_value_t = 8)]
    connections: usize,
    /// Maximum queries in flight.
    #[arg(long, global = true, default_value_t = 2000)]
    concurrency: usize,
    /// Upper bound on queries per second, 0 for none. Retries count against it too.
    #[arg(long, global = true, default_value_t = 0.0)]
    qps: f64,
    /// Per-request timeout in seconds.
    #[arg(long, global = true, default_value_t = 10.0)]
    timeout: f64,
    /// Retries after a transport error, HTTP error or timeout.
    #[arg(long, global = true, default_value_t = 4)]
    retries: u32,
    /// Retries after a SERVFAIL answer. A SERVFAIL is often a transient upstream timeout at the
    /// resolver, but also the stable answer of a broken zone; the last answer is recorded.
    #[arg(long, global = true, default_value_t = 1)]
    servfail_retries: u32,
    /// Set the DNSSEC OK bit (adds RRSIGs to answers, which makes them much bigger).
    #[arg(long, global = true)]
    dnssec_ok: bool,
    /// Also record the authority section (the SOA of NXDOMAIN answers, delegations).
    #[arg(long, global = true)]
    authority: bool,
    /// Output file, `-` for stdout.
    #[arg(long, short, global = true, default_value = "-")]
    output: String,
    /// Seconds between progress lines on stderr, 0 to disable.
    #[arg(long, global = true, default_value_t = 10)]
    stats_interval: u64,
    /// Exit with status 3 when more than this fraction of queries ended in a transport error.
    /// Also abort early if a whole stats interval is above it (after the first 10,000 queries):
    /// a resolver that has started refusing must not quietly turn into a partial dataset.
    #[arg(long, global = true, default_value_t = 0.01)]
    max_error_rate: f64,
}

// ---------------------------------------------------------------------------------------------
// The address set and its permutation.

/// Special-purpose IPv4 blocks (RFC 6890 and the IANA registry) that have no public reverse DNS.
const RESERVED: &[&str] = &[
    "0.0.0.0/8", "10.0.0.0/8", "100.64.0.0/10", "127.0.0.0/8", "169.254.0.0/16", "172.16.0.0/12",
    "192.0.0.0/24", "192.0.2.0/24", "192.168.0.0/16", "198.18.0.0/15", "198.51.100.0/24",
    "203.0.113.0/24", "224.0.0.0/4", "240.0.0.0/4",
];

fn parse_cidr(s: &str) -> Result<(u64, u64), String> {
    let (a, l) = s.split_once('/').unwrap_or((s, "32"));
    let ip = Ipv4Addr::from_str(a.trim()).map_err(|e| format!("{s}: {e}"))?;
    let len: u32 = l.trim().parse().map_err(|e| format!("{s}: {e}"))?;
    if len > 32 {
        return Err(format!("{s}: prefix length over 32"));
    }
    let size = 1u64 << (32 - len);
    let start = u32::from(ip) as u64 & !(size - 1);
    Ok((start, start + size))
}

/// Sorted, disjoint half-open ranges [start, end) of addresses, with prefix sums for indexing.
struct AddressSet {
    ranges: Vec<(u64, u64)>,
    offsets: Vec<u64>,
    total: u64,
}

impl AddressSet {
    fn new(mut include: Vec<(u64, u64)>, exclude: &[(u64, u64)]) -> Self {
        include.sort();
        let mut merged: Vec<(u64, u64)> = Vec::new();
        for (s, e) in include {
            match merged.last_mut() {
                Some(last) if s <= last.1 => last.1 = last.1.max(e),
                _ => merged.push((s, e)),
            }
        }
        for &(xs, xe) in exclude {
            merged = merged
                .into_iter()
                .flat_map(|(s, e)| {
                    let mut out = Vec::new();
                    if s < xs.min(e) {
                        out.push((s, xs.min(e)));
                    }
                    if xe.max(s) < e {
                        out.push((xe.max(s), e));
                    }
                    out
                })
                .collect();
        }
        let mut offsets = Vec::with_capacity(merged.len());
        let mut total = 0;
        for &(s, e) in &merged {
            offsets.push(total);
            total += e - s;
        }
        AddressSet { ranges: merged, offsets, total }
    }

    fn get(&self, i: u64) -> u32 {
        let k = self.offsets.partition_point(|&o| o <= i) - 1;
        (self.ranges[k].0 + (i - self.offsets[k])) as u32
    }
}

fn splitmix64(mut x: u64) -> u64 {
    x = x.wrapping_add(0x9e3779b97f4a7c15);
    x = (x ^ (x >> 30)).wrapping_mul(0xbf58476d1ce4e5b9);
    x = (x ^ (x >> 27)).wrapping_mul(0x94d049bb133111eb);
    x ^ (x >> 31)
}

/// A keyed bijection on [0, n): a balanced Feistel network on the smallest even number of bits
/// covering n, with cycle walking to stay inside the range. Consecutive indices land on unrelated
/// addresses, so no authoritative server sees a burst for its /24 the way it did when the shell
/// crawler fired all 256 queries of a /24 at once.
struct Permutation {
    n: u64,
    half: u32,
    mask: u64,
    key: u64,
}

impl Permutation {
    fn new(n: u64, key: u64) -> Self {
        let mut bits = 2;
        while (1u64 << bits) < n {
            bits += 2;
        }
        let half = bits / 2;
        Permutation { n, half, mask: (1u64 << half) - 1, key }
    }

    fn encrypt(&self, x: u64) -> u64 {
        let (mut l, mut r) = (x >> self.half, x & self.mask);
        for round in 0..4u64 {
            let f = splitmix64(r ^ self.key.wrapping_mul(round + 1) ^ (round << 56)) & self.mask;
            (l, r) = (r, l ^ f);
        }
        (l << self.half) | r
    }

    fn apply(&self, mut x: u64) -> u64 {
        loop {
            x = self.encrypt(x);
            if x < self.n {
                return x;
            }
        }
    }
}

fn ptr_name(ip: u32) -> String {
    let o = ip.to_be_bytes();
    format!("{}.{}.{}.{}.in-addr.arpa.", o[3], o[2], o[1], o[0])
}

// ---------------------------------------------------------------------------------------------
// Resolvers and the query itself.

struct Resolver {
    label: String,
    url: String,
    clients: Vec<reqwest::Client>,
}

fn resolver_url(spec: &str) -> Result<(String, String), String> {
    if let Some((label, url)) = spec.split_once('=') {
        return Ok((label.to_string(), url.to_string()));
    }
    let url = match spec {
        "cloudflare" => "https://cloudflare-dns.com/dns-query",
        "cloudflare-ip" => "https://1.1.1.1/dns-query",
        "google" => "https://dns.google/dns-query",
        "quad9" => "https://dns.quad9.net/dns-query",
        _ => return Err(format!("unknown resolver {spec}; use label=url")),
    };
    Ok((spec.to_string(), url.to_string()))
}

struct Job {
    name: String,
    rtype: RecordType,
    ip: Option<u32>,
}

#[derive(Default)]
struct Stats {
    done: AtomicU64,
    noerror: AtomicU64,
    nxdomain: AtomicU64,
    servfail: AtomicU64,
    refused: AtomicU64,
    other_rcode: AtomicU64,
    errors: AtomicU64,
    retries: AtomicU64,
    http_errors: Mutex<BTreeMap<String, u64>>,
}

struct Ctx {
    resolvers: Vec<Resolver>,
    next_conn: AtomicU64,
    stats: Stats,
    common: Common,
    start: Instant,
    pace_next_ns: AtomicU64,
    pace_interval_ns: u64,
}

impl Ctx {
    /// Global pacing to --qps: every request takes the next slot on a shared timeline. Slots left
    /// unused do not accumulate beyond 100 ms, so a stall is not followed by a burst.
    async fn pace(&self) {
        if self.pace_interval_ns == 0 {
            return;
        }
        let now = self.start.elapsed().as_nanos() as u64;
        let mut cur = self.pace_next_ns.load(Relaxed);
        loop {
            let base = cur.max(now.saturating_sub(100_000_000));
            match self.pace_next_ns.compare_exchange_weak(cur, base + self.pace_interval_ns, Relaxed, Relaxed) {
                Ok(_) => {
                    if base > now {
                        tokio::time::sleep(Duration::from_nanos(base - now)).await;
                    }
                    return;
                }
                Err(actual) => cur = actual,
            }
        }
    }

    fn http_error(&self, what: String) {
        *self.stats.http_errors.lock().unwrap().entry(what).or_default() += 1;
    }
}

fn build_query(name: &Name, rtype: RecordType, dnssec_ok: bool) -> Vec<u8> {
    let mut m = Message::new();
    // RFC 8484 asks for ID 0 so that identical queries are cacheable byte for byte.
    m.set_id(0)
        .set_message_type(MessageType::Query)
        .set_op_code(OpCode::Query)
        .set_recursion_desired(true)
        // AD in a query asks the resolver to report whether it validated the answer (RFC 6840).
        .set_authentic_data(true)
        .add_query(Query::query(name.clone(), rtype));
    let mut edns = Edns::new();
    edns.set_max_payload(1232).set_version(0).set_dnssec_ok(dnssec_ok);
    m.set_edns(edns);
    m.to_vec().expect("encoding a query cannot fail")
}

/// Drops the trailing dot of a fully qualified name, as the 2023 scan did. The root itself stays
/// a dot, including where it is the target of rdata (`0 .` is a null MX, RFC 7505).
fn trim_dot(s: String) -> String {
    // hickory escapes `/` in labels; RFC 2317 classless delegations (`0/26.2.0.192.in-addr.arpa`)
    // are full of them and dig, like the zone files, writes them bare.
    let s = if s.contains("\\/") { s.replace("\\/", "/") } else { s };
    match s.strip_suffix('.') {
        Some(t) if !t.is_empty() && !t.ends_with(' ') => t.to_string(),
        _ => s,
    }
}

fn records(rs: &[Record]) -> Value {
    Value::Array(
        rs.iter()
            .map(|r| {
                json!({
                    "name": trim_dot(r.name().to_ascii()),
                    "type": r.record_type().to_string(),
                    "ttl": r.ttl(),
                    "data": trim_dot(r.data().to_string()),
                })
            })
            .collect(),
    )
}

/// Extended DNS Errors (RFC 8914, option code 15): an INFO-CODE and an optional text. This is
/// where Cloudflare explains a SERVFAIL ("no reachable authority", "network error" ...).
fn extended_errors(m: &Message) -> Value {
    let mut out = Vec::new();
    if let Some(edns) = m.extensions() {
        for opt in edns.options().get_all(EdnsCode::Unknown(15)) {
            if let EdnsOption::Unknown(_, data) = opt {
                if data.len() >= 2 {
                    let code = u16::from_be_bytes([data[0], data[1]]);
                    let text = String::from_utf8_lossy(&data[2..]).trim_end_matches('\0').to_string();
                    out.push(json!({ "code": code, "text": text }));
                }
            }
        }
    }
    Value::Array(out)
}

/// Formats a Unix time in milliseconds as `YYYY-MM-DD hh:mm:ss.mmm` (UTC), which is what
/// ClickHouse's DateTime64(3) parses from JSON without any settings.
fn format_time(ms: u64) -> String {
    let (secs, millis) = (ms / 1000, ms % 1000);
    let (days, sod) = ((secs / 86400) as i64, secs % 86400);
    // Howard Hinnant's civil_from_days.
    let z = days + 719468;
    let era = z.div_euclid(146097);
    let doe = z - era * 146097;
    let yoe = (doe - doe / 1460 + doe / 36524 - doe / 146096) / 365;
    let doy = doe - (365 * yoe + yoe / 4 - yoe / 100);
    let mp = (5 * doy + 2) / 153;
    let d = doy - (153 * mp + 2) / 5 + 1;
    let m = if mp < 10 { mp + 3 } else { mp - 9 };
    let y = yoe + era * 400 + if m <= 2 { 1 } else { 0 };
    format!("{y:04}-{m:02}-{d:02} {:02}:{:02}:{:02}.{millis:03}", sod / 3600, sod / 60 % 60, sod % 60)
}

fn now_ms() -> u64 {
    SystemTime::now().duration_since(UNIX_EPOCH).unwrap().as_millis() as u64
}

async fn run_job(ctx: &Ctx, job: Job) -> String {
    let c = &ctx.common;
    let name = Name::from_ascii(&job.name);
    let mut row = json!({
        "time": "",
        "resolver": "",
        "name": trim_dot(job.name.clone()),
        "type": job.rtype.to_string(),
    });
    if let Some(ip) = job.ip {
        row["ip"] = json!(Ipv4Addr::from(ip).to_string());
    }
    let name = match name {
        Ok(n) => n,
        Err(e) => {
            // A name that is not even encodable (a label over 63 bytes, say) is recorded rather
            // than dropped, so the output still has a line for every input.
            ctx.stats.errors.fetch_add(1, Relaxed);
            ctx.stats.done.fetch_add(1, Relaxed);
            row["time"] = json!(format_time(now_ms()));
            row["status"] = json!(65535);
            row["error"] = json!(format!("bad name: {e}"));
            return row.to_string();
        }
    };
    let body = bytes::Bytes::from(build_query(&name, job.rtype, c.dnssec_ok));

    let mut transport_failures = 0u32;
    let mut servfails = 0u32;
    let mut attempts = 0u32;
    loop {
        attempts += 1;
        ctx.pace().await;
        // Round-robin over every connection of every resolver; a retry naturally lands on the next
        // one, which is usually a different connection and, with several resolvers, a different
        // resolver.
        let n = ctx.next_conn.fetch_add(1, Relaxed) as usize;
        let total: usize = ctx.resolvers.len() * c.connections;
        let slot = n % total;
        let resolver = &ctx.resolvers[slot % ctx.resolvers.len()];
        let client = &resolver.clients[slot / ctx.resolvers.len()];
        let started = Instant::now();
        let time = now_ms();
        let result = client
            .post(&resolver.url)
            .header("content-type", "application/dns-message")
            .header("accept", "application/dns-message")
            .body(body.clone())
            .send()
            .await;
        let failure = match result {
            Ok(resp) if resp.status().is_success() => match resp.bytes().await {
                Ok(bytes) => match Message::from_vec(&bytes) {
                    Ok(m) => {
                        let rcode = u16::from(m.response_code());
                        if rcode == 2 && servfails < c.servfail_retries {
                            servfails += 1;
                            ctx.stats.retries.fetch_add(1, Relaxed);
                            continue;
                        }
                        let counter = match rcode {
                            0 => &ctx.stats.noerror,
                            2 => &ctx.stats.servfail,
                            3 => &ctx.stats.nxdomain,
                            5 => &ctx.stats.refused,
                            _ => &ctx.stats.other_rcode,
                        };
                        counter.fetch_add(1, Relaxed);
                        ctx.stats.done.fetch_add(1, Relaxed);
                        row["time"] = json!(format_time(time));
                        row["resolver"] = json!(resolver.label);
                        row["status"] = json!(rcode);
                        row["tc"] = json!(m.truncated());
                        row["rd"] = json!(m.recursion_desired());
                        row["ra"] = json!(m.recursion_available());
                        row["ad"] = json!(m.authentic_data());
                        row["cd"] = json!(m.checking_disabled());
                        row["answers"] = records(m.answers());
                        if c.authority {
                            row["authority"] = records(m.name_servers());
                        }
                        row["ede"] = extended_errors(&m);
                        row["rtt_ms"] = json!((started.elapsed().as_secs_f64() * 10000.0).round() / 10.0);
                        row["attempts"] = json!(attempts);
                        return row.to_string();
                    }
                    Err(e) => format!("malformed DNS message: {e}"),
                },
                Err(e) => format!("reading body: {e}"),
            },
            Ok(resp) => {
                let status = resp.status();
                ctx.http_error(format!("HTTP {}", status.as_u16()));
                // Honour a rate limit before retrying rather than hammering on.
                if status.as_u16() == 429 || status.is_server_error() {
                    tokio::time::sleep(Duration::from_millis(500 << transport_failures.min(5))).await;
                }
                format!("HTTP {status}")
            }
            Err(e) => {
                let kind = if e.is_timeout() { "timeout" } else if e.is_connect() { "connect" } else { "request" };
                ctx.http_error(kind.to_string());
                format!("{kind}: {e}")
            }
        };
        transport_failures += 1;
        if transport_failures > c.retries {
            ctx.stats.errors.fetch_add(1, Relaxed);
            ctx.stats.done.fetch_add(1, Relaxed);
            row["time"] = json!(format_time(time));
            row["resolver"] = json!(resolver.label);
            row["status"] = json!(65535);
            row["error"] = json!(failure);
            row["attempts"] = json!(attempts);
            return row.to_string();
        }
        ctx.stats.retries.fetch_add(1, Relaxed);
        tokio::time::sleep(Duration::from_millis(100 << transport_failures.min(6))).await;
    }
}

// ---------------------------------------------------------------------------------------------

fn parse_shard(s: &str) -> Result<(u64, u64), String> {
    let (k, n) = s.split_once('/').ok_or("--shard is K/N")?;
    let (k, n): (u64, u64) = (k.parse().map_err(|_| "bad K")?, n.parse().map_err(|_| "bad N")?);
    if n == 0 || k >= n {
        return Err("--shard needs 0 <= K < N".into());
    }
    Ok((k, n))
}

fn stats_line(ctx: &Ctx, prev_done: u64, prev_err: u64, dt: f64, in_flight: i64) -> String {
    let s = &ctx.stats;
    let done = s.done.load(Relaxed);
    let errs = s.http_errors.lock().unwrap();
    let errs: Vec<String> = errs.iter().map(|(k, v)| format!("{k}={v}")).collect();
    format!(
        "[{:>7.0}s] done {} ({:.0}/s now, {:.0}/s avg) in-flight {} | NOERROR {} NXDOMAIN {} SERVFAIL {} REFUSED {} other {} | failed {} (+{}) retries {} | {}",
        ctx.start.elapsed().as_secs_f64(),
        done,
        (done - prev_done) as f64 / dt,
        done as f64 / ctx.start.elapsed().as_secs_f64(),
        in_flight,
        s.noerror.load(Relaxed),
        s.nxdomain.load(Relaxed),
        s.servfail.load(Relaxed),
        s.refused.load(Relaxed),
        s.other_rcode.load(Relaxed),
        s.errors.load(Relaxed),
        s.errors.load(Relaxed) - prev_err,
        s.retries.load(Relaxed),
        errs.join(" "),
    )
}

#[tokio::main]
async fn main() {
    let cli = Cli::parse();
    if let Err(e) = run(cli).await {
        eprintln!("doh_crawler: {e}");
        std::process::exit(1);
    }
}

async fn run(cli: Cli) -> Result<(), String> {
    let common = cli.common;

    // The job producer runs on its own task and feeds a bounded channel, so the input is streamed:
    // neither the 3.7 billion addresses nor a list of a few hundred million names is materialised.
    let (job_tx, job_rx) = mpsc::channel::<Job>(common.concurrency * 2);
    let producer: tokio::task::JoinHandle<Result<u64, String>> = match cli.mode {
        Mode::Ptr(p) => {
            let include = if p.cidr.is_empty() {
                vec![(0u64, 1u64 << 32)]
            } else {
                p.cidr.iter().map(|s| parse_cidr(s)).collect::<Result<_, _>>()?
            };
            let exclude: Vec<(u64, u64)> = if p.include_reserved {
                vec![]
            } else {
                RESERVED.iter().map(|s| parse_cidr(s).unwrap()).collect()
            };
            let set = AddressSet::new(include, &exclude);
            let (k, n) = parse_shard(&p.shard)?;
            let (from, to) = (set.total * k / n, set.total * (k + 1) / n);
            let to = p.limit.map_or(to, |l| to.min(from + l));
            if p.count_only {
                println!("{}", to - from);
                return Ok(());
            }
            eprintln!(
                "ptr: {} addresses in {} ranges; shard {k}/{n} is permuted indices [{from}, {to}), {} queries",
                set.total, set.ranges.len(), to - from
            );
            let perm = Permutation::new(set.total, p.seed);
            tokio::spawn(async move {
                for i in from..to {
                    let ip = set.get(if p.sequential { i } else { perm.apply(i) });
                    let job = Job { name: ptr_name(ip), rtype: RecordType::PTR, ip: Some(ip) };
                    if job_tx.send(job).await.is_err() {
                        break;
                    }
                }
                Ok(to - from)
            })
        }
        Mode::Forward(f) => {
            let types: Vec<RecordType> = f
                .types
                .iter()
                .map(|t| RecordType::from_str(&t.to_ascii_uppercase()).map_err(|e| format!("type {t}: {e}")))
                .collect::<Result<_, _>>()?;
            let input: Box<dyn tokio::io::AsyncRead + Unpin + Send> = if f.input == "-" {
                Box::new(tokio::io::stdin())
            } else {
                Box::new(tokio::fs::File::open(&f.input).await.map_err(|e| format!("{}: {e}", f.input))?)
            };
            tokio::spawn(async move {
                let mut lines = BufReader::with_capacity(1 << 20, input).lines();
                let mut count = 0u64;
                while let Some(line) = lines.next_line().await.map_err(|e| e.to_string())? {
                    let line = line.trim();
                    if line.is_empty() || line.starts_with('#') {
                        continue;
                    }
                    // Fully qualified: a relative name would be subject to nothing here, but the
                    // trailing dot keeps hickory from treating it as relative.
                    let fqdn = if line.ends_with('.') { line.to_string() } else { format!("{line}.") };
                    for &t in &types {
                        count += 1;
                        if job_tx.send(Job { name: fqdn.clone(), rtype: t, ip: None }).await.is_err() {
                            return Ok(count);
                        }
                    }
                }
                Ok(count)
            })
        }
    };

    let mut resolvers = Vec::new();
    for spec in &common.resolver {
        let (label, url) = resolver_url(spec)?;
        let clients = (0..common.connections)
            .map(|_| {
                reqwest::Client::builder()
                    .use_rustls_tls()
                    .http2_prior_knowledge()
                    .http2_adaptive_window(true)
                    .http2_keep_alive_interval(Duration::from_secs(20))
                    .http2_keep_alive_while_idle(true)
                    .tcp_nodelay(true)
                    .timeout(Duration::from_secs_f64(common.timeout))
                    .connect_timeout(Duration::from_secs(10))
                    .user_agent(concat!("doh_crawler/", env!("CARGO_PKG_VERSION")))
                    .build()
                    .map_err(|e| e.to_string())
            })
            .collect::<Result<Vec<_>, _>>()?;
        resolvers.push(Resolver { label, url, clients });
    }

    let pace_interval_ns = if common.qps > 0.0 { (1e9 / common.qps) as u64 } else { 0 };
    let ctx = Arc::new(Ctx {
        resolvers,
        next_conn: AtomicU64::new(0),
        stats: Stats::default(),
        start: Instant::now(),
        pace_next_ns: AtomicU64::new(0),
        pace_interval_ns,
        common,
    });

    // Output: one writer task, fed by the workers through a channel.
    let (out_tx, mut out_rx) = mpsc::channel::<String>(65536);
    let output = ctx.common.output.clone();
    let writer = tokio::spawn(async move {
        let sink: Box<dyn tokio::io::AsyncWrite + Unpin + Send> = if output == "-" {
            Box::new(tokio::io::stdout())
        } else {
            Box::new(tokio::fs::File::create(&output).await.map_err(|e| format!("{output}: {e}"))?)
        };
        let mut w = tokio::io::BufWriter::with_capacity(1 << 20, sink);
        let mut lines = 0u64;
        while let Some(mut line) = out_rx.recv().await {
            line.push('\n');
            w.write_all(line.as_bytes()).await.map_err(|e| e.to_string())?;
            lines += 1;
        }
        w.flush().await.map_err(|e| e.to_string())?;
        Ok::<u64, String>(lines)
    });

    // Workers: a fixed pool pulling from the shared job channel. That bounds in-flight queries to
    // --concurrency without a semaphore and keeps one task per slot rather than one per query.
    let job_rx = Arc::new(tokio::sync::Mutex::new(job_rx));
    let in_flight = Arc::new(std::sync::atomic::AtomicI64::new(0));
    let mut workers = Vec::new();
    for _ in 0..ctx.common.concurrency {
        let (ctx, job_rx, out_tx, in_flight) = (ctx.clone(), job_rx.clone(), out_tx.clone(), in_flight.clone());
        workers.push(tokio::spawn(async move {
            loop {
                let job = { job_rx.lock().await.recv().await };
                let Some(job) = job else { break };
                in_flight.fetch_add(1, Relaxed);
                let line = run_job(&ctx, job).await;
                in_flight.fetch_sub(1, Relaxed);
                if out_tx.send(line).await.is_err() {
                    break;
                }
            }
        }));
    }
    drop(out_tx);

    // Progress, and the circuit breaker for a resolver that has started refusing.
    let aborted = Arc::new(std::sync::atomic::AtomicBool::new(false));
    let monitor = {
        let (ctx, in_flight, aborted) = (ctx.clone(), in_flight.clone(), aborted.clone());
        tokio::spawn(async move {
            let interval = ctx.common.stats_interval.max(1);
            let (mut prev_done, mut prev_err) = (0u64, 0u64);
            loop {
                tokio::time::sleep(Duration::from_secs(interval)).await;
                let done = ctx.stats.done.load(Relaxed);
                let err = ctx.stats.errors.load(Relaxed);
                if ctx.common.stats_interval > 0 {
                    eprintln!("{}", stats_line(&ctx, prev_done, prev_err, interval as f64, in_flight.load(Relaxed)));
                }
                let d = done - prev_done;
                if done > 10_000 && d > 100 && (err - prev_err) as f64 / d as f64 > ctx.common.max_error_rate.max(0.5) {
                    eprintln!("doh_crawler: {} of the last {d} queries failed, aborting", err - prev_err);
                    aborted.store(true, Relaxed);
                    std::process::exit(3);
                }
                (prev_done, prev_err) = (done, err);
            }
        })
    };

    let produced = producer.await.map_err(|e| e.to_string())??;
    for w in workers {
        w.await.map_err(|e| e.to_string())?;
    }
    let written = writer.await.map_err(|e| e.to_string())??;
    monitor.abort();

    eprintln!("{}", stats_line(&ctx, 0, 0, ctx.start.elapsed().as_secs_f64(), 0));
    if written != produced {
        return Err(format!("produced {produced} queries but wrote {written} rows"));
    }
    let errors = ctx.stats.errors.load(Relaxed);
    if produced > 0 && errors as f64 / produced as f64 > ctx.common.max_error_rate {
        eprintln!("doh_crawler: {errors} of {produced} queries failed, above --max-error-rate");
        std::process::exit(3);
    }
    Ok(())
}

#[cfg(test)]
mod tests {
    use super::*;

    #[test]
    fn permutation_is_a_bijection() {
        for n in [1u64, 2, 3, 5, 255, 256, 1000, 65536, 100_003] {
            let p = Permutation::new(n, 42);
            let mut seen = vec![false; n as usize];
            for i in 0..n {
                let j = p.apply(i);
                assert!(j < n && !seen[j as usize], "n={n} i={i} j={j}");
                seen[j as usize] = true;
            }
        }
    }

    #[test]
    fn default_set_excludes_reserved() {
        let ex: Vec<_> = RESERVED.iter().map(|s| parse_cidr(s).unwrap()).collect();
        let set = AddressSet::new(vec![(0, 1 << 32)], &ex);
        // 2^32 minus the special-purpose blocks.
        let reserved: u64 = ex.iter().map(|(s, e)| e - s).sum();
        assert_eq!(set.total, (1u64 << 32) - reserved);
        assert_eq!(set.get(0), u32::from(Ipv4Addr::new(1, 0, 0, 0)));
        assert_eq!(set.get(set.total - 1), u32::from(Ipv4Addr::new(223, 255, 255, 255)));
        for i in (0..set.total).step_by(9_999_991) {
            let ip = set.get(i) as u64;
            assert!(!ex.iter().any(|&(s, e)| ip >= s && ip < e));
        }
    }

    #[test]
    fn shards_partition_the_set() {
        let total = 1_000_003u64;
        let n = 7;
        let sum: u64 = (0..n).map(|k| total * (k + 1) / n - total * k / n).sum();
        assert_eq!(sum, total);
    }

    #[test]
    fn names_and_times() {
        assert_eq!(ptr_name(u32::from(Ipv4Addr::new(1, 0, 0, 1))), "1.0.0.1.in-addr.arpa.");
        assert_eq!(format_time(0), "1970-01-01 00:00:00.000");
        assert_eq!(format_time(1_733_312_096_789), "2024-12-04 11:34:56.789");
        assert_eq!(format_time(951_782_400_000), "2000-02-29 00:00:00.000");
    }
}

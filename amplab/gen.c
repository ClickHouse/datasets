/* The AMPLab Big Data Benchmark's rankings and uservisits tables, rebuilt.
 *
 *     gen rankings|uservisits <pages> <visits> <dictdir>   > out.tsv
 *
 * Berkeley's copy is gone - s3://big-data-benchmark answers 403 to everything and the project
 * page is a 404 - so this regenerates data of the same shape. It is not the same bytes and
 * cannot be: the generator's seed was never published. What *was* published, and what this
 * matches exactly, is the scale table from the benchmark page:
 *
 *     suffix    rankings rows   rankings bytes   uservisits rows   uservisits bytes
 *     /tiny/            1,200          77.6 KB            10,000            1.7 MB
 *     /1node/      18,000,000          1.28 GB       155,000,000           25.4 GB
 *     /5nodes/     90,000,000          6.38 GB       775,000,000          126.8 GB
 *
 * The field semantics come from Intel's HiBench, which is what Berkeley used
 * (Intel-bigdata/HiBench, autogen/src/main/java/HiBench/{HiveData,HtmlCore,Visit}.java):
 *
 *   url           10 to 100 random lowercase letters, uniform length
 *   pageRank      the page's inbound link count - *not* a random number, which is the whole
 *                 point of the benchmark's join: a page with a high rank is a page with many
 *                 uservisits rows, and queries 2 and 3 depend on that correlation
 *   avgDuration   1..99
 *   sourceIP      a.b.c.d with a,d in 1..254 and b,c in 0..254
 *   visitDate     uniform between the epoch and 2012-05-01, which is the hard-coded range in
 *                 Visit.java and the reason this data stops in 2012
 *   adRevenue     a float in [0,1)
 *   UserAgent     one of 34 strings, drawn with the published frequency weights
 *   cCode, lCode  ISO3 country and country-LANGUAGE, from Java's locale table as HiBench does
 *   searchWord    one of 1,000 words sampled from HiBench's own 99,171-word list
 *   duration      1..10
 *
 * In-degree is the one thing invented here. HiBench gets it by generating a corpus of HTML
 * documents and counting the links; those documents were sampled from Common Crawl and are
 * not reproducible, so the distribution is modelled instead - a Zipf law over a pseudorandom
 * ordering of the pages, scaled so that the totals land exactly on the published row counts.
 * ZIPF_S is the exponent; at 0.9 the most-linked page of the 1node scale has a few thousand
 * inbound links, which is the right order for a corpus of eighteen million.
 *
 * Both tables are derived from the same function of the page id, so pageRank and the number
 * of uservisits rows for a URL agree by construction rather than by being joined afterwards.
 */
#include <inttypes.h>
#include <math.h>
#include <stdio.h>
#include <stdlib.h>
#include <string.h>
#include <time.h>

#define ZIPF_S 0.9
#define EPOCH_END 1335830400L           /* 2012-05-01T00:00:00Z, Visit.java's dateRange */

/* splitmix64: a deterministic stream per page id, so any row can be regenerated on its own. */
static inline uint64_t mix(uint64_t x) {
    x += 0x9e3779b97f4a7c15ULL;
    x = (x ^ (x >> 30)) * 0xbf58476d1ce4e5b9ULL;
    x = (x ^ (x >> 27)) * 0x94d049bb133111ebULL;
    return x ^ (x >> 31);
}
typedef struct { uint64_t s; } rng;
static inline uint64_t next(rng *r) { return mix(r->s++); }
static inline uint32_t below(rng *r, uint32_t n) { return (uint32_t)((next(r) >> 16) % n); }
static inline double unit(rng *r) { return (double)(next(r) >> 11) / 9007199254740992.0; }

/* The page's pseudorandom position in the Zipf ranking: popularity must not follow the id. */
static inline double weight(uint64_t id, uint64_t pages) {
    double rank = (double)((mix(id ^ 0x5bf03635UL) >> 11) % pages);
    return pow(rank + 1.0, -ZIPF_S);
}

static int url_of(uint64_t id, char *out) {
    rng r = { mix(id ^ 0xc0ffeeULL) };
    int len = 10 + (int)below(&r, 91);
    for (int i = 0; i < len; i++) out[i] = 'a' + (char)below(&r, 26);
    return len;
}

/* A dictionary file, one entry a line, kept as one blob plus an index. */
typedef struct { char **v; int n; } dict;
static dict load(const char *dir, const char *name) {
    char path[4096]; snprintf(path, sizeof path, "%s/%s", dir, name);
    FILE *f = fopen(path, "r"); if (!f) { perror(path); exit(1); }
    dict d = { NULL, 0 }; int cap = 1024; d.v = malloc(cap * sizeof *d.v);
    char *line = NULL; size_t sz = 0; ssize_t n;
    while ((n = getline(&line, &sz, f)) > 0) {
        while (n && (line[n-1] == '\n' || line[n-1] == '\r')) line[--n] = 0;
        if (!n) continue;
        if (d.n == cap) { cap *= 2; d.v = realloc(d.v, cap * sizeof *d.v); }
        d.v[d.n++] = strdup(line);
    }
    free(line); fclose(f);
    if (!d.n) { fprintf(stderr, "%s is empty\n", path); exit(1); }
    return d;
}

int main(int argc, char **argv) {
    if (argc < 5) { fprintf(stderr, "usage: gen rankings|uservisits <pages> <visits> <dictdir>\n"); return 1; }
    const char *what = argv[1];
    uint64_t pages = strtoull(argv[2], NULL, 10);
    uint64_t visits = strtoull(argv[3], NULL, 10);
    const char *dir = argv[4];
    int want_visits = strcmp(what, "uservisits") == 0;
    if (!want_visits && strcmp(what, "rankings")) { fprintf(stderr, "unknown table %s\n", what); return 1; }
    if (visits < pages) { fprintf(stderr, "every page needs at least one visit\n"); return 1; }

    dict ua = {0}, cc = {0}, sw = {0};
    if (want_visits) { ua = load(dir, "user_agents.txt"); cc = load(dir, "country_codes.txt"); sw = load(dir, "search_keys.txt"); }

    /* Pass one: the normalising constant. No storage - the weight is a function of the id. */
    double total = 0;
    for (uint64_t i = 0; i < pages; i++) total += weight(i, pages);
    double extra = (double)(visits - pages);   /* one link each is guaranteed; share out the rest */

    /* Pass two. `ideal` is the running target and `done` what has been emitted, so the rounding
     * error never accumulates and the last page absorbs whatever is left: the totals come out
     * exactly on the published figures rather than near them. */
    static char buf[1 << 20]; size_t len = 0;
    char url[128];
    double ideal = 0; uint64_t done = 0;
    for (uint64_t i = 0; i < pages; i++) {
        ideal += weight(i, pages) / total * extra;
        uint64_t want = (uint64_t)(ideal + 0.5) + (i + 1);          /* +1 each, cumulative */
        if (i + 1 == pages) want = visits;
        uint32_t refs = (uint32_t)(want - done);
        done = want;

        int ulen = url_of(i, url);
        rng r = { mix(i ^ 0x9e3779b9ULL) };

        if (!want_visits) {
            len += snprintf(buf + len, sizeof buf - len, "%.*s\t%u\t%u\n",
                            ulen, url, refs, 1 + below(&r, 99));
        } else {
            for (uint32_t k = 0; k < refs; k++) {
                /* Capped just below one. HiBench prints Float.toString(nextFloat()), which
                 * is always < 1; six decimal places are not, because anything from 0.9999995
                 * up rounds to "1.000000" - 91 rows in 155 million did, and adRevenue is
                 * documented as a fraction. */
                double rev = unit(&r); if (rev > 0.999999) rev = 0.999999;
                time_t t = (time_t)(unit(&r) * EPOCH_END);
                struct tm g; gmtime_r(&t, &g);
                const char *c = cc.v[below(&r, cc.n)];
                const char *sep = strchr(c, ',');
                len += snprintf(buf + len, sizeof buf - len,
                        "%u.%u.%u.%u\t%.*s\t%04d-%02d-%02d\t%.6f\t%s\t%.*s\t%s\t%s\t%u\n",
                        1 + below(&r, 254), below(&r, 255), below(&r, 255), 1 + below(&r, 254),
                        ulen, url,
                        g.tm_year + 1900, g.tm_mon + 1, g.tm_mday,
                        rev,
                        ua.v[below(&r, ua.n)],
                        (int)(sep - c), c, sep + 1,
                        sw.v[below(&r, sw.n)],
                        1 + below(&r, 10));
                if (len > sizeof buf - 2048) { fwrite(buf, 1, len, stdout); len = 0; }
            }
        }
        if (len > sizeof buf - 2048) { fwrite(buf, 1, len, stdout); len = 0; }
    }
    if (len) fwrite(buf, 1, len, stdout);
    fprintf(stderr, "%s: %" PRIu64 " rows\n", what, want_visits ? visits : pages);
    return 0;
}

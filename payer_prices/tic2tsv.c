/* Transparency in Coverage in-network rates file (JSON) to TabSeparated rows.
 *
 *     gzip -dc file.json.gz | tic2tsv <file_id> <items.tsv> <rates.tsv> <providers.tsv> <header.json>
 *
 * The in-network rate files insurers publish are one JSON object each, up to 15 GB gzipped and
 * ~43 times that as text: a file of UnitedHealthcare's is hundreds of gigabytes of JSON. Nothing
 * is held whole. This is a recursive-descent reader over a buffered stream that knows the CMS
 * schema (github.com/CMSgov/price-transparency-guide, in-network-rates, versions 1.x and 2.0) and
 * writes rows as it goes, into three tables:
 *
 *   items      one per in_network element: the billing code, its name and description, the
 *              negotiation arrangement, bundled codes and covered services.
 *   rates      one per negotiated price: which item (file_id, item), which negotiated_rates
 *              element and which price within it, the provider groups it applies to - their ids -
 *              and the price itself.
 *   providers  one per provider group: the group's id, its NPIs and its TIN. A group given inline
 *              in a negotiated_rates element rather than by reference gets an id of its own
 *              (2^62 + n), so both kinds join the same way. A provider_references element with a
 *              `location` - the group list is in a separate file - is one row with no NPIs and
 *              the location.
 *
 * Key order is free in JSON and insurers use that freedom - the item's billing code can come
 * after its rates - so nothing that has to be written early depends on anything that can come
 * late: rates carry the item's number, not its code. The only things buffered are one
 * provider_references element (its id can follow its groups) and one negotiated_rates element
 * (its provider ids can follow its prices), both small.
 *
 * Nothing is dropped. A key the schema does not have is kept in the row's `extra` map, its value
 * re-serialised as compact JSON; so is a known key whose value has an unexpected type, and the
 * text of a number that is not one.
 *
 * Writes a summary of the file (its header fields and row counts) as JSON at the end, and exits
 * 3 when the input is not valid JSON or ends early - the file's fault - with what it read so far
 * in the summary and the error in it. Any other failure is exit 1.
 */
#include <errno.h>
#include <stdarg.h>
#include <stdint.h>
#include <stdio.h>
#include <stdlib.h>
#include <string.h>

/* ------------------------------------------------------------------------------------------ */
/* Input                                                                                      */

static unsigned char ibuf[1 << 20];
static size_t ipos, ilen;
static int ieof;
static unsigned long long consumed;   /* bytes read, for error messages */

static void die_input(const char *fmt, ...);

static inline int peekc(void) {
    if (ipos == ilen) {
        if (ieof) return -1;
        ilen = fread(ibuf, 1, sizeof ibuf, stdin);
        ipos = 0;
        if (ilen == 0) { ieof = 1; return -1; }
    }
    return ibuf[ipos];
}
static inline int getch(void) {
    int c = peekc();
    if (c >= 0) { ipos++; consumed++; }
    return c;
}
static inline int ws(void) {           /* skips whitespace, returns the next char unconsumed */
    for (;;) {
        int c = peekc();
        if (c == ' ' || c == '\n' || c == '\r' || c == '\t') { ipos++; consumed++; continue; }
        return c;
    }
}
static void expect(int ch) {
    int c = ws();
    if (c != ch) die_input("expected '%c', found %s", ch, c < 0 ? "end of input" : (char[]){(char)c, 0});
    getch();
}

/* ------------------------------------------------------------------------------------------ */
/* Growable strings                                                                           */

typedef struct { char *p; size_t n, cap; } str;

static void s_reserve(str *s, size_t add) {
    if (s->n + add + 1 > s->cap) {
        size_t c = s->cap ? s->cap : 64;
        while (c < s->n + add + 1) c *= 2;
        s->p = realloc(s->p, c);
        if (!s->p) { fprintf(stderr, "tic2tsv: out of memory\n"); exit(1); }
        s->cap = c;
    }
}
static inline void s_putc(str *s, char c) { s_reserve(s, 1); s->p[s->n++] = c; s->p[s->n] = 0; }
static void s_put(str *s, const char *a, size_t n) { s_reserve(s, n); memcpy(s->p + s->n, a, n); s->n += n; s->p[s->n] = 0; }
static void s_puts(str *s, const char *a) { s_put(s, a, strlen(a)); }
static inline void s_clear(str *s) { s->n = 0; if (s->p) s->p[0] = 0; }

/* ------------------------------------------------------------------------------------------ */
/* Errors                                                                                     */

static const char *summary_path;
static void write_summary(const char *error);

static void die_input(const char *fmt, ...) {
    char msg[512];
    va_list ap; va_start(ap, fmt); vsnprintf(msg, sizeof msg, fmt, ap); va_end(ap);
    char full[700];
    snprintf(full, sizeof full, "%s at byte %llu", msg, consumed);
    write_summary(full);
    fprintf(stderr, "tic2tsv: %s\n", full);
    exit(3);
}

/* ------------------------------------------------------------------------------------------ */
/* JSON values                                                                                */

static void put_utf8(str *s, unsigned cp) {
    if (cp < 0x80) s_putc(s, (char)cp);
    else if (cp < 0x800) { s_putc(s, 0xC0 | (cp >> 6)); s_putc(s, 0x80 | (cp & 0x3F)); }
    else if (cp < 0x10000) { s_putc(s, 0xE0 | (cp >> 12)); s_putc(s, 0x80 | ((cp >> 6) & 0x3F)); s_putc(s, 0x80 | (cp & 0x3F)); }
    else { s_putc(s, 0xF0 | (cp >> 18)); s_putc(s, 0x80 | ((cp >> 12) & 0x3F)); s_putc(s, 0x80 | ((cp >> 6) & 0x3F)); s_putc(s, 0x80 | (cp & 0x3F)); }
}
static unsigned hex4(void) {
    unsigned v = 0;
    for (int i = 0; i < 4; i++) {
        int c = getch(), d;
        if (c >= '0' && c <= '9') d = c - '0';
        else if (c >= 'a' && c <= 'f') d = c - 'a' + 10;
        else if (c >= 'A' && c <= 'F') d = c - 'A' + 10;
        else { die_input("bad \\u escape"); d = 0; }
        v = v * 16 + d;
    }
    return v;
}
/* Reads a string (the opening quote not yet consumed) into s, unescaped. */
static void read_string(str *s) {
    s_clear(s);
    ws();
    if (getch() != '"') die_input("expected a string");
    for (;;) {
        /* Fast path: copy a run of plain bytes straight from the buffer. */
        if (ipos < ilen) {
            size_t i = ipos;
            while (i < ilen && ibuf[i] != '"' && ibuf[i] != '\\') i++;
            if (i > ipos) { s_put(s, (char *)ibuf + ipos, i - ipos); consumed += i - ipos; ipos = i; }
        }
        int c = getch();
        if (c < 0) die_input("unterminated string");
        if (c == '"') return;
        if (c != '\\') { s_putc(s, (char)c); continue; }
        c = getch();
        switch (c) {
            case '"': s_putc(s, '"'); break;
            case '\\': s_putc(s, '\\'); break;
            case '/': s_putc(s, '/'); break;
            case 'b': s_putc(s, '\b'); break;
            case 'f': s_putc(s, '\f'); break;
            case 'n': s_putc(s, '\n'); break;
            case 'r': s_putc(s, '\r'); break;
            case 't': s_putc(s, '\t'); break;
            case 'u': {
                unsigned cp = hex4();
                if (cp >= 0xD800 && cp < 0xDC00 && peekc() == '\\') {
                    getch();
                    if (getch() != 'u') die_input("bad surrogate pair");
                    unsigned lo = hex4();
                    cp = 0x10000 + ((cp - 0xD800) << 10) + (lo - 0xDC00);
                }
                put_utf8(s, cp);
                break;
            }
            default: die_input("bad escape");
        }
    }
}

/* Value kinds, for scalars read as text. */
enum { V_NULL, V_STRING, V_NUMBER, V_BOOL, V_OBJECT, V_ARRAY };

static void capture(str *out);   /* re-serialises any value as compact JSON */

static void json_escape_into(str *out, const str *s) {
    s_putc(out, '"');
    for (size_t i = 0; i < s->n; i++) {
        unsigned char c = (unsigned char)s->p[i];
        if (c == '"' || c == '\\') { s_putc(out, '\\'); s_putc(out, (char)c); }
        else if (c < 0x20) { char b[8]; snprintf(b, sizeof b, "\\u%04x", c); s_puts(out, b); }
        else s_putc(out, (char)c);
    }
    s_putc(out, '"');
}

static void read_number_text(str *s) {
    s_clear(s);
    for (;;) {
        int c = peekc();
        if ((c >= '0' && c <= '9') || c == '-' || c == '+' || c == '.' || c == 'e' || c == 'E') { s_putc(s, (char)getch()); }
        else break;
    }
    if (s->n == 0) die_input("expected a value");
}
static void read_literal(const char *lit) {
    for (const char *p = lit; *p; p++) if (getch() != *p) die_input("bad literal");
}

/* Reads any value as text: a string unescaped, a number or bool as written, null as empty.
 * An object or array is re-serialised as compact JSON. Returns the kind. */
static int read_text(str *s) {
    int c = ws();
    switch (c) {
        case '"': read_string(s); return V_STRING;
        case 'n': read_literal("null"); s_clear(s); return V_NULL;
        case 't': read_literal("true"); s_clear(s); s_puts(s, "true"); return V_BOOL;
        case 'f': read_literal("false"); s_clear(s); s_puts(s, "false"); return V_BOOL;
        case '{': s_clear(s); capture(s); return V_OBJECT;
        case '[': s_clear(s); capture(s); return V_ARRAY;
        default: read_number_text(s); return V_NUMBER;
    }
}

static str tmp_cap;
static void capture(str *out) {
    int c = ws();
    if (c == '{') {
        getch(); s_putc(out, '{');
        if (ws() == '}') { getch(); s_putc(out, '}'); return; }
        for (int first = 1;; first = 0) {
            if (!first) s_putc(out, ',');
            str k = {0}; read_string(&k); json_escape_into(out, &k); free(k.p);
            expect(':'); s_putc(out, ':');
            capture(out);
            c = ws(); getch();
            if (c == '}') { s_putc(out, '}'); return; }
            if (c != ',') die_input("expected ',' or '}'");
        }
    } else if (c == '[') {
        getch(); s_putc(out, '[');
        if (ws() == ']') { getch(); s_putc(out, ']'); return; }
        for (int first = 1;; first = 0) {
            if (!first) s_putc(out, ',');
            capture(out);
            c = ws(); getch();
            if (c == ']') { s_putc(out, ']'); return; }
            if (c != ',') die_input("expected ',' or ']'");
        }
    } else if (c == '"') {
        str v = {0}; read_string(&v); json_escape_into(out, &v); free(v.p);
    } else if (c == 'n') { read_literal("null"); s_puts(out, "null"); }
    else if (c == 't') { read_literal("true"); s_puts(out, "true"); }
    else if (c == 'f') { read_literal("false"); s_puts(out, "false"); }
    else { read_number_text(&tmp_cap); s_put(out, tmp_cap.p, tmp_cap.n); }
}

/* Iterating objects and arrays. */
#define OBJECT_LOOP(key) \
    expect('{'); \
    if (ws() == '}') getch(); \
    else for (int _more = 1; _more; ) { \
        read_string(&key); expect(':');
#define OBJECT_LOOP_END \
        { int _c = ws(); getch(); if (_c == '}') _more = 0; else if (_c != ',') die_input("expected ',' or '}'"); } \
    }
#define ARRAY_LOOP \
    expect('['); \
    if (ws() == ']') getch(); \
    else for (int _more = 1; _more; ) {
#define ARRAY_LOOP_END \
        { int _c = ws(); getch(); if (_c == ']') _more = 0; else if (_c != ',') die_input("expected ',' or ']'"); } \
    }

/* ------------------------------------------------------------------------------------------ */
/* Output                                                                                     */

static FILE *f_items, *f_rates, *f_prov;
static unsigned long long file_id;

static void tsv(FILE *f, const str *s) {
    for (size_t i = 0; i < s->n; i++) {
        char c = s->p[i];
        switch (c) {
            case '\\': fputs("\\\\", f); break;
            case '\t': fputs("\\t", f); break;
            case '\n': fputs("\\n", f); break;
            case '\r': fputs("\\r", f); break;
            case '\0': fputs("\\0", f); break;
            default: putc_unlocked(c, f);
        }
    }
}
/* A string inside an Array/Map/Tuple literal of a TabSeparated field: escaped once, for the
 * literal, with tab and newline as \t and \n (ClickHouse does not TSV-unescape such a field). */
static void lit(str *out, const char *p, size_t n) {
    s_putc(out, '\'');
    for (size_t i = 0; i < n; i++) {
        char c = p[i];
        switch (c) {
            case '\\': s_puts(out, "\\\\"); break;
            case '\'': s_puts(out, "\\'"); break;
            case '\t': s_puts(out, "\\t"); break;
            case '\n': s_puts(out, "\\n"); break;
            case '\r': s_puts(out, "\\r"); break;
            case '\0': s_puts(out, "\\0"); break;
            default: s_putc(out, c);
        }
    }
    s_putc(out, '\'');
}
/* A Map(String, String) literal built incrementally: "{" ... "}". */
static void map_add(str *m, const str *k, const str *v) {
    s_putc(m, m->n ? ',' : '{');
    lit(m, k->p ? k->p : "", k->n);
    s_putc(m, ':');
    lit(m, v->p ? v->p : "", v->n);
}
static void map_out(FILE *f, const str *m) {
    if (m->n) { fwrite(m->p, 1, m->n, f); putc_unlocked('}', f); }
    else fputs("{}", f);
}

/* ------------------------------------------------------------------------------------------ */
/* Provider group ids                                                                         */

/* An id is a number in the schema; written as an integer it is used as is. Anything else - a
 * decimal, a string that is not digits - is hashed (FNV-1a) with the top bit set, the same way
 * wherever it appears, so references still join. */
static unsigned long long id_of(const str *s) {
    int digits = s->n > 0 && s->n <= 19;
    for (size_t i = 0; i < s->n && digits; i++) if (s->p[i] < '0' || s->p[i] > '9') digits = 0;
    if (digits) return strtoull(s->p, NULL, 10);
    /* 12.0 is 12 */
    if (s->n > 2 && s->p[s->n - 2] == '.' && s->p[s->n - 1] == '0') {
        int ok = 1;
        for (size_t i = 0; i + 2 < s->n; i++) if (s->p[i] < '0' || s->p[i] > '9') ok = 0;
        if (ok) return strtoull(s->p, NULL, 10);
    }
    unsigned long long h = 1469598103934665603ULL;
    for (size_t i = 0; i < s->n; i++) { h ^= (unsigned char)s->p[i]; h *= 1099511628211ULL; }
    return h | (1ULL << 63);
}
static unsigned long long inline_seq;   /* ids for groups given inline */

/* ------------------------------------------------------------------------------------------ */
/* Header                                                                                     */

static str h_entity_name, h_entity_type, h_plan_name, h_plan_id_type, h_plan_id, h_plan_market_type,
           h_last_updated_on, h_version, h_extra, h_extra_json;
static unsigned long long n_items, n_rates, n_prices, n_groups, n_refs;
static int summary_written;

static void json_field(FILE *f, const char *k, const str *v, int comma) {
    str e = {0};
    json_escape_into(&e, v);
    fprintf(f, "%s\"%s\":%s", comma ? "," : "", k, e.p);
    free(e.p);
}
static void write_summary(const char *error) {
    if (summary_written || !summary_path) return;
    summary_written = 1;
    if (f_items) fflush(f_items);
    if (f_rates) fflush(f_rates);
    if (f_prov) fflush(f_prov);
    FILE *f = fopen(summary_path, "w");
    if (!f) return;
    fputc('{', f);
    json_field(f, "reporting_entity_name", &h_entity_name, 0);
    json_field(f, "reporting_entity_type", &h_entity_type, 1);
    json_field(f, "plan_name", &h_plan_name, 1);
    json_field(f, "plan_id_type", &h_plan_id_type, 1);
    json_field(f, "plan_id", &h_plan_id, 1);
    json_field(f, "plan_market_type", &h_plan_market_type, 1);
    json_field(f, "last_updated_on", &h_last_updated_on, 1);
    json_field(f, "version", &h_version, 1);
    /* header_extra as a JSON object of strings, which JSONEachRow reads into a Map. */
    fprintf(f, ",\"header_extra\":{%s}", h_extra_json.n ? h_extra_json.p : "");
    fprintf(f, ",\"items\":%llu,\"rates\":%llu,\"prices\":%llu,\"provider_groups\":%llu,\"provider_references\":%llu,\"json_bytes\":%llu",
            n_items, n_rates, n_prices, n_groups, n_refs, consumed);
    str er = {0}; if (error) s_puts(&er, error);
    json_field(f, "error", &er, 1);
    free(er.p);
    fputs("}\n", f);
    fclose(f);
}

/* ------------------------------------------------------------------------------------------ */
/* provider_references and provider groups                                                    */

typedef struct { str npi; str npi_other; str tin_type; str tin_value; str extra; } group_t;

/* Reads one provider group object: {"npi": [...], "tin": {"type": ..., "value": ...}} */
static void read_group(group_t *g) {
    str k = {0}, v = {0};
    s_clear(&g->npi); s_clear(&g->npi_other); s_clear(&g->tin_type); s_clear(&g->tin_value); s_clear(&g->extra);
    OBJECT_LOOP(k)
        if (!strcmp(k.p, "npi") && ws() == '[') {
            int first_n = 1, first_o = 1;
            ARRAY_LOOP
                int kind = read_text(&v);
                int digits = (kind == V_NUMBER || kind == V_STRING) && v.n > 0 && v.n <= 19;
                for (size_t i = 0; i < v.n && digits; i++) if (v.p[i] < '0' || v.p[i] > '9') digits = 0;
                if (digits) { s_puts(&g->npi, first_n ? "" : ","); s_put(&g->npi, v.p, v.n); first_n = 0; }
                else { if (!first_o) s_putc(&g->npi_other, ','); lit(&g->npi_other, v.p ? v.p : "", v.n); first_o = 0; }
            ARRAY_LOOP_END
        } else if (!strcmp(k.p, "tin") && ws() == '{') {
            str tk = {0};
            OBJECT_LOOP(tk)
                if (!strcmp(tk.p, "type")) read_text(&g->tin_type);
                else if (!strcmp(tk.p, "value")) read_text(&g->tin_value);
                else { read_text(&v); str kk = {0}; s_puts(&kk, "tin."); s_put(&kk, tk.p, tk.n); map_add(&g->extra, &kk, &v); free(kk.p); }
            OBJECT_LOOP_END
            free(tk.p);
        } else { read_text(&v); map_add(&g->extra, &k, &v); }
    OBJECT_LOOP_END
    free(k.p); free(v.p);
}

static void write_group(unsigned long long gid, unsigned idx, const group_t *g, const str *location,
                        int is_inline, const str *ref_extra) {
    fprintf(f_prov, "%llu\t%llu\t%u\t[", file_id, gid, idx);
    if (g && g->npi.n) fwrite(g->npi.p, 1, g->npi.n, f_prov);
    fputs("]\t[", f_prov);
    if (g && g->npi_other.n) fwrite(g->npi_other.p, 1, g->npi_other.n, f_prov);
    fputs("]\t", f_prov);
    if (g) tsv(f_prov, &g->tin_type);
    putc_unlocked('\t', f_prov);
    if (g) tsv(f_prov, &g->tin_value);
    putc_unlocked('\t', f_prov);
    if (location) tsv(f_prov, location);
    fprintf(f_prov, "\t%d\t", is_inline);
    /* extra: the group's own keys, then the reference's */
    str m = {0};
    if (g && g->extra.n) s_put(&m, g->extra.p, g->extra.n);
    if (ref_extra && ref_extra->n) {
        if (m.n) { s_putc(&m, ','); s_put(&m, ref_extra->p + 1, ref_extra->n - 1); }
        else s_put(&m, ref_extra->p, ref_extra->n);
    }
    map_out(f_prov, &m);
    free(m.p);
    putc_unlocked('\n', f_prov);
    n_groups++;
}

/* One provider_references element: {"provider_group_id": n, "provider_groups": [...]} or
 * {"provider_group_id": n, "location": url}. The id can come after the groups, so the groups are
 * held until the element ends. */
static void read_provider_reference(void) {
    str k = {0}, v = {0}, idtext = {0}, location = {0}, extra = {0};
    group_t *groups = NULL; size_t ng = 0, cap = 0;
    OBJECT_LOOP(k)
        if (!strcmp(k.p, "provider_group_id")) read_text(&idtext);
        else if (!strcmp(k.p, "location")) read_text(&location);
        else if (!strcmp(k.p, "provider_groups") && ws() == '[') {
            ARRAY_LOOP
                if (ng == cap) { cap = cap ? cap * 2 : 8; groups = realloc(groups, cap * sizeof *groups); memset(groups + ng, 0, (cap - ng) * sizeof *groups); }
                read_group(&groups[ng++]);
            ARRAY_LOOP_END
        } else { read_text(&v); map_add(&extra, &k, &v); }
    OBJECT_LOOP_END
    unsigned long long gid = id_of(&idtext);
    if (ng == 0) write_group(gid, 0, NULL, &location, 0, &extra);
    for (size_t i = 0; i < ng; i++) write_group(gid, (unsigned)i, &groups[i], &location, 0, i == 0 ? &extra : NULL);
    for (size_t i = 0; i < cap; i++) { free(groups[i].npi.p); free(groups[i].npi_other.p); free(groups[i].tin_type.p); free(groups[i].tin_value.p); free(groups[i].extra.p); }
    free(groups);
    n_refs++;
    free(k.p); free(v.p); free(idtext.p); free(location.p); free(extra.p);
}

/* ------------------------------------------------------------------------------------------ */
/* in_network                                                                                 */

typedef struct {
    str negotiated_type, negotiated_rate, expiration_date, service_code, billing_class, setting,
        modifier, additional_information, extra;
    int rate_kind;
} price_t;

static void read_string_array_lit(str *out) {   /* ["a","b"] -> 'a','b' (literal body) */
    str v = {0};
    s_clear(out);
    int first = 1;
    ARRAY_LOOP
        read_text(&v);
        if (!first) s_putc(out, ',');
        lit(out, v.p ? v.p : "", v.n);
        first = 0;
    ARRAY_LOOP_END
    free(v.p);
}

static void read_price(price_t *p) {
    str k = {0}, v = {0};
    s_clear(&p->negotiated_type); s_clear(&p->negotiated_rate); s_clear(&p->expiration_date);
    s_clear(&p->service_code); s_clear(&p->billing_class); s_clear(&p->setting); s_clear(&p->modifier);
    s_clear(&p->additional_information); s_clear(&p->extra);
    p->rate_kind = V_NULL;
    OBJECT_LOOP(k)
        if (!strcmp(k.p, "negotiated_type")) read_text(&p->negotiated_type);
        else if (!strcmp(k.p, "negotiated_rate")) p->rate_kind = read_text(&p->negotiated_rate);
        else if (!strcmp(k.p, "expiration_date")) read_text(&p->expiration_date);
        else if (!strcmp(k.p, "service_code") && ws() == '[') read_string_array_lit(&p->service_code);
        else if (!strcmp(k.p, "billing_class")) read_text(&p->billing_class);
        else if (!strcmp(k.p, "setting")) read_text(&p->setting);
        else if (!strcmp(k.p, "billing_code_modifier") && ws() == '[') read_string_array_lit(&p->modifier);
        else if (!strcmp(k.p, "additional_information")) read_text(&p->additional_information);
        else { read_text(&v); map_add(&p->extra, &k, &v); }
    OBJECT_LOOP_END
    free(k.p); free(v.p);
}

/* One negotiated_rates element. Its provider ids can come after its prices, so the prices are
 * held until the element ends; then one rates row per price. */
static void read_rate(unsigned long long item, unsigned rate_no) {
    str k = {0}, v = {0}, refs = {0}, extra = {0};
    price_t *prices = NULL; size_t np = 0, cap = 0;
    int first_ref = 1;
    OBJECT_LOOP(k)
        if (!strcmp(k.p, "provider_references") && ws() == '[') {
            ARRAY_LOOP
                read_text(&v);
                char b[24]; snprintf(b, sizeof b, "%s%llu", first_ref ? "" : ",", id_of(&v));
                s_puts(&refs, b); first_ref = 0;
            ARRAY_LOOP_END
        } else if (!strcmp(k.p, "provider_groups") && ws() == '[') {
            group_t g = {0};
            unsigned idx = 0;
            unsigned long long gid = (1ULL << 62) + (++inline_seq);
            ARRAY_LOOP
                read_group(&g);
                write_group(gid, idx++, &g, NULL, 1, NULL);
            ARRAY_LOOP_END
            free(g.npi.p); free(g.npi_other.p); free(g.tin_type.p); free(g.tin_value.p); free(g.extra.p);
            char b[24]; snprintf(b, sizeof b, "%s%llu", first_ref ? "" : ",", gid);
            s_puts(&refs, b); first_ref = 0;
        } else if (!strcmp(k.p, "negotiated_prices") && ws() == '[') {
            ARRAY_LOOP
                if (np == cap) { cap = cap ? cap * 2 : 8; prices = realloc(prices, cap * sizeof *prices); memset(prices + np, 0, (cap - np) * sizeof *prices); }
                read_price(&prices[np++]);
            ARRAY_LOOP_END
        } else { read_text(&v); map_add(&extra, &k, &v); }
    OBJECT_LOOP_END
    if (np == 0) {
        /* A rate with no prices is still a fact about the file: one row, no price. */
        if (np == cap) { cap = 1; prices = calloc(1, sizeof *prices); }
        np = 1;
    }
    for (size_t i = 0; i < np; i++) {
        price_t *p = &prices[i];
        fprintf(f_rates, "%llu\t%llu\t%u\t%u\t[", file_id, item, rate_no, (unsigned)i);
        if (refs.n) fwrite(refs.p, 1, refs.n, f_rates);
        fputs("]\t", f_rates);
        tsv(f_rates, &p->negotiated_type); putc_unlocked('\t', f_rates);
        /* negotiated_rate: a number, or NULL with its text kept in extra */
        str m = {0};
        if (p->extra.n) s_put(&m, p->extra.p, p->extra.n);
        if (i == 0 && extra.n) { if (m.n) { s_putc(&m, ','); s_put(&m, extra.p + 1, extra.n - 1); } else s_put(&m, extra.p, extra.n); }
        int ok = 0;
        if (p->negotiated_rate.n && (p->rate_kind == V_NUMBER || p->rate_kind == V_STRING)) {
            char *end; errno = 0;
            strtod(p->negotiated_rate.p, &end);
            ok = errno == 0 && end == p->negotiated_rate.p + p->negotiated_rate.n;
        }
        if (ok) fwrite(p->negotiated_rate.p, 1, p->negotiated_rate.n, f_rates);
        else {
            fputs("\\N", f_rates);
            if (p->negotiated_rate.n) { str kk = {0}; s_puts(&kk, "negotiated_rate"); map_add(&m, &kk, &p->negotiated_rate); free(kk.p); }
        }
        putc_unlocked('\t', f_rates);
        tsv(f_rates, &p->expiration_date); fputs("\t[", f_rates);
        if (p->service_code.n) fwrite(p->service_code.p, 1, p->service_code.n, f_rates);
        fputs("]\t", f_rates);
        tsv(f_rates, &p->billing_class); putc_unlocked('\t', f_rates);
        tsv(f_rates, &p->setting); fputs("\t[", f_rates);
        if (p->modifier.n) fwrite(p->modifier.p, 1, p->modifier.n, f_rates);
        fputs("]\t", f_rates);
        tsv(f_rates, &p->additional_information); putc_unlocked('\t', f_rates);
        map_out(f_rates, &m);
        putc_unlocked('\n', f_rates);
        free(m.p);
        n_prices++;
    }
    for (size_t i = 0; i < cap; i++) {
        price_t *p = &prices[i];
        free(p->negotiated_type.p); free(p->negotiated_rate.p); free(p->expiration_date.p); free(p->service_code.p);
        free(p->billing_class.p); free(p->setting.p); free(p->modifier.p); free(p->additional_information.p); free(p->extra.p);
    }
    free(prices);
    n_rates++;
    free(k.p); free(v.p); free(refs.p); free(extra.p);
}

/* bundled_codes / covered_services: [{billing_code_type, billing_code_type_version, billing_code,
 * description}] -> Array(Tuple(...)) literal body. A key outside those four goes into the item's
 * extra as "<field>[<n>].<key>". */
static void read_codes_lit(str *out, str *item_extra, const char *field) {
    str k = {0}, v = {0}, t = {0}, ver = {0}, code = {0}, desc = {0};
    s_clear(out);
    int first = 1;
    unsigned n = 0;
    ARRAY_LOOP
        s_clear(&t); s_clear(&ver); s_clear(&code); s_clear(&desc);
        if (ws() == '{') {
            OBJECT_LOOP(k)
                if (!strcmp(k.p, "billing_code_type")) read_text(&t);
                else if (!strcmp(k.p, "billing_code_type_version")) read_text(&ver);
                else if (!strcmp(k.p, "billing_code")) read_text(&code);
                else if (!strcmp(k.p, "description")) read_text(&desc);
                else {
                    read_text(&v);
                    char b[96]; snprintf(b, sizeof b, "%s[%u].", field, n);
                    str kk = {0}; s_puts(&kk, b); s_put(&kk, k.p, k.n);
                    map_add(item_extra, &kk, &v); free(kk.p);
                }
            OBJECT_LOOP_END
        } else read_text(&code);
        n++;
        if (!first) s_putc(out, ',');
        s_putc(out, '(');
        lit(out, t.p ? t.p : "", t.n); s_putc(out, ',');
        lit(out, ver.p ? ver.p : "", ver.n); s_putc(out, ',');
        lit(out, code.p ? code.p : "", code.n); s_putc(out, ',');
        lit(out, desc.p ? desc.p : "", desc.n);
        s_putc(out, ')');
        first = 0;
    ARRAY_LOOP_END
    free(k.p); free(v.p); free(t.p); free(ver.p); free(code.p); free(desc.p);
}

static void read_item(void) {
    unsigned long long item = ++n_items;
    str k = {0}, v = {0}, arr = {0}, name = {0}, ctype = {0}, cver = {0}, code = {0}, desc = {0},
        sev = {0}, bundled = {0}, covered = {0}, extra = {0};
    unsigned rate_no = 0;
    OBJECT_LOOP(k)
        if (!strcmp(k.p, "negotiated_rates") && ws() == '[') {
            ARRAY_LOOP
                read_rate(item, ++rate_no);
            ARRAY_LOOP_END
        }
        else if (!strcmp(k.p, "negotiation_arrangement")) read_text(&arr);
        else if (!strcmp(k.p, "name")) read_text(&name);
        else if (!strcmp(k.p, "billing_code_type")) read_text(&ctype);
        else if (!strcmp(k.p, "billing_code_type_version")) read_text(&cver);
        else if (!strcmp(k.p, "billing_code")) read_text(&code);
        else if (!strcmp(k.p, "description")) read_text(&desc);
        else if (!strcmp(k.p, "severity_of_illness")) read_text(&sev);
        else if (!strcmp(k.p, "bundled_codes") && ws() == '[') read_codes_lit(&bundled, &extra, "bundled_codes");
        else if (!strcmp(k.p, "covered_services") && ws() == '[') read_codes_lit(&covered, &extra, "covered_services");
        else { read_text(&v); map_add(&extra, &k, &v); }
    OBJECT_LOOP_END
    fprintf(f_items, "%llu\t%llu\t", file_id, item);
    tsv(f_items, &arr); putc_unlocked('\t', f_items);
    tsv(f_items, &name); putc_unlocked('\t', f_items);
    tsv(f_items, &ctype); putc_unlocked('\t', f_items);
    tsv(f_items, &cver); putc_unlocked('\t', f_items);
    tsv(f_items, &code); putc_unlocked('\t', f_items);
    tsv(f_items, &desc); putc_unlocked('\t', f_items);
    tsv(f_items, &sev); fputs("\t[", f_items);
    if (bundled.n) fwrite(bundled.p, 1, bundled.n, f_items);
    fputs("]\t[", f_items);
    if (covered.n) fwrite(covered.p, 1, covered.n, f_items);
    fprintf(f_items, "]\t%u\t", rate_no);
    map_out(f_items, &extra);
    putc_unlocked('\n', f_items);
    free(k.p); free(v.p); free(arr.p); free(name.p); free(ctype.p); free(cver.p); free(code.p);
    free(desc.p); free(sev.p); free(bundled.p); free(covered.p); free(extra.p);
}

/* ------------------------------------------------------------------------------------------ */

int main(int argc, char **argv) {
    if (argc != 6) {
        fprintf(stderr, "usage: tic2tsv <file_id> <items.tsv> <rates.tsv> <providers.tsv> <summary.json>  < file.json\n");
        return 1;
    }
    file_id = strtoull(argv[1], NULL, 10);
    summary_path = argv[5];
    static char ob1[1 << 20], ob2[1 << 20], ob3[1 << 20];
    f_items = fopen(argv[2], "w"); f_rates = fopen(argv[3], "w"); f_prov = fopen(argv[4], "w");
    if (!f_items || !f_rates || !f_prov) { perror("tic2tsv: opening outputs"); return 1; }
    setvbuf(f_items, ob1, _IOFBF, sizeof ob1);
    setvbuf(f_rates, ob2, _IOFBF, sizeof ob2);
    setvbuf(f_prov, ob3, _IOFBF, sizeof ob3);

    str k = {0}, v = {0};
    /* A UTF-8 byte order mark, which some insurers write. */
    if (peekc() == 0xEF) { getch(); getch(); getch(); }
    OBJECT_LOOP(k)
        if (!strcmp(k.p, "in_network") && ws() == '[') {
            ARRAY_LOOP read_item(); ARRAY_LOOP_END
        } else if (!strcmp(k.p, "provider_references") && ws() == '[') {
            ARRAY_LOOP read_provider_reference(); ARRAY_LOOP_END
        }
        else if (!strcmp(k.p, "reporting_entity_name")) read_text(&h_entity_name);
        else if (!strcmp(k.p, "reporting_entity_type")) read_text(&h_entity_type);
        else if (!strcmp(k.p, "plan_name")) read_text(&h_plan_name);
        else if (!strcmp(k.p, "plan_id_type")) read_text(&h_plan_id_type);
        else if (!strcmp(k.p, "plan_id")) read_text(&h_plan_id);
        else if (!strcmp(k.p, "plan_market_type")) read_text(&h_plan_market_type);
        else if (!strcmp(k.p, "last_updated_on")) read_text(&h_last_updated_on);
        else if (!strcmp(k.p, "version")) read_text(&h_version);
        else {
            read_text(&v); map_add(&h_extra, &k, &v);
            if (h_extra_json.n) s_putc(&h_extra_json, ',');
            json_escape_into(&h_extra_json, &k); s_putc(&h_extra_json, ':'); json_escape_into(&h_extra_json, &v);
        }
    OBJECT_LOOP_END
    if (ws() >= 0) die_input("data after the end of the document");
    if (fflush(f_items) || fflush(f_rates) || fflush(f_prov) || ferror(f_items) || ferror(f_rates) || ferror(f_prov)) {
        perror("tic2tsv: writing"); return 1;
    }
    write_summary(NULL);
    fclose(f_items); fclose(f_rates); fclose(f_prov);
    fprintf(stderr, "tic2tsv: %llu items, %llu rates, %llu prices, %llu provider groups in %llu references, %llu bytes\n",
            n_items, n_rates, n_prices, n_groups, n_refs, consumed);
    return 0;
}

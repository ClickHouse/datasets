// metadata.h: the crawler's `metadata` column - a JSON writer, and what OpenSSL knows about a TLS
// connection and its certificates, as JSON. Everything here is a pure function of an SSL or X509
// object; minicrawl_crawler.cpp decides when to call it.
#pragma once

#include <openssl/asn1.h>
#include <openssl/bn.h>
#include <openssl/ct.h>
#include <openssl/evp.h>
#include <openssl/ocsp.h>
#include <openssl/ssl.h>
#include <openssl/tls1.h>
#include <openssl/x509.h>
#include <openssl/x509v3.h>

#include <arpa/inet.h>

#include <cstdint>
#include <cstdio>
#include <ctime>
#include <string>
#include <string_view>
#include <vector>

namespace metadata
{

// ---- JSON ------------------------------------------------------------------------------------

// Appends a JSON string. Valid UTF-8 is copied; a byte that is not part of a valid sequence (a
// Latin-1 certificate subject, say) becomes \u00XX, so the document always parses - ClickHouse's
// JSON parser rejects invalid UTF-8.
inline void appendJsonString(std::string & out, std::string_view s)
{
    out.push_back('"');
    const auto * p = reinterpret_cast<const unsigned char *>(s.data());
    size_t n = s.size();
    char buf[8];
    for (size_t i = 0; i < n;)
    {
        unsigned char c = p[i];
        if (c < 0x80)
        {
            if (c == '"' || c == '\\') { out.push_back('\\'); out.push_back(static_cast<char>(c)); }
            else if (c == '\n') out.append("\\n");
            else if (c == '\t') out.append("\\t");
            else if (c == '\r') out.append("\\r");
            else if (c < 0x20 || c == 0x7f) { std::snprintf(buf, sizeof(buf), "\\u%04x", c); out.append(buf); }
            else out.push_back(static_cast<char>(c));
            ++i;
            continue;
        }
        size_t len = c >= 0xf0 && c <= 0xf4 ? 4 : c >= 0xe0 ? 3 : c >= 0xc2 && c <= 0xdf ? 2 : 0;
        bool ok = len && i + len <= n;
        for (size_t k = 1; ok && k < len; ++k)
            ok = (p[i + k] & 0xc0) == 0x80;
        if (ok && len == 3)   // no overlongs, no surrogates
            ok = !(c == 0xe0 && p[i + 1] < 0xa0) && !(c == 0xed && p[i + 1] >= 0xa0);
        if (ok && len == 4)
            ok = !(c == 0xf0 && p[i + 1] < 0x90) && !(c == 0xf4 && p[i + 1] >= 0x90);
        if (ok)
        {
            out.append(reinterpret_cast<const char *>(p + i), len);
            i += len;
        }
        else
        {
            std::snprintf(buf, sizeof(buf), "\\u%04x", c);
            out.append(buf);
            ++i;
        }
    }
    out.push_back('"');
}

// A streaming writer: separators are its business, so callers only say what comes next.
class Json
{
public:
    std::string out;

    Json & beginObject() { separate(); out.push_back('{'); first.push_back(true); return *this; }
    Json & endObject() { out.push_back('}'); first.pop_back(); return *this; }
    Json & beginArray() { separate(); out.push_back('['); first.push_back(true); return *this; }
    Json & endArray() { out.push_back(']'); first.pop_back(); return *this; }
    Json & key(std::string_view k) { separate(); appendJsonString(out, k); out.push_back(':'); after_key = true; return *this; }

    Json & value(std::string_view s) { separate(); appendJsonString(out, s); return *this; }
    Json & value(const char * s) { if (s) return value(std::string_view(s)); return null(); }
    Json & value(const std::string & s) { return value(std::string_view(s)); }
    Json & value(bool b) { separate(); out.append(b ? "true" : "false"); return *this; }
    Json & value(int64_t x) { separate(); out.append(std::to_string(x)); return *this; }
    Json & value(uint64_t x) { separate(); out.append(std::to_string(x)); return *this; }
    Json & value(int x) { return value(static_cast<int64_t>(x)); }
    Json & value(long long x) { return value(static_cast<int64_t>(x)); }
    Json & value(unsigned x) { return value(static_cast<uint64_t>(x)); }
    Json & value(double x) { separate(); char b[32]; std::snprintf(b, sizeof(b), "%.17g", x); out.append(b); return *this; }
    Json & null() { separate(); out.append("null"); return *this; }
    // A document that is already JSON (an object or array of its own).
    Json & raw(std::string_view j) { separate(); out.append(j); return *this; }

    template <typename T>
    Json & field(std::string_view k, const T & v) { key(k); return value(v); }

    Json & stringArray(std::string_view k, const std::vector<std::string> & v)
    {
        key(k).beginArray();
        for (const auto & s : v)
            value(s);
        return endArray();
    }

private:
    void separate()
    {
        if (after_key) { after_key = false; return; }
        if (first.empty()) return;
        if (!first.back()) out.push_back(',');
        first.back() = false;
    }

    std::vector<bool> first;
    bool after_key = false;
};

// ---- Small conversions -------------------------------------------------------------------------

inline std::string hex(const unsigned char * p, size_t n)
{
    static const char digits[] = "0123456789abcdef";
    std::string s(n * 2, '0');
    for (size_t i = 0; i < n; ++i)
    {
        s[2 * i] = digits[p[i] >> 4];
        s[2 * i + 1] = digits[p[i] & 15];
    }
    return s;
}

inline std::string base64(const unsigned char * p, size_t n)
{
    std::string s(4 * ((n + 2) / 3) + 1, '\0');
    int len = EVP_EncodeBlock(reinterpret_cast<unsigned char *>(s.data()), p, static_cast<int>(n));
    s.resize(len > 0 ? static_cast<size_t>(len) : 0);
    return s;
}

inline std::string sha256Hex(const unsigned char * p, size_t n)
{
    unsigned char md[EVP_MAX_MD_SIZE];
    unsigned int len = 0;
    EVP_Digest(p, n, md, &len, EVP_sha256(), nullptr);
    return hex(md, len);
}

// Seconds since the epoch; 0 if absent or unparsable.
inline int64_t asn1Time(const ASN1_TIME * t)
{
    std::tm tm{};
    if (!t || !ASN1_TIME_to_tm(t, &tm))
        return 0;
    return static_cast<int64_t>(timegm(&tm));
}

inline std::string objText(const ASN1_OBJECT * o, bool numeric)
{
    char buf[128];
    int len = OBJ_obj2txt(buf, sizeof(buf), o, numeric ? 1 : 0);
    return len > 0 ? std::string(buf, std::min<size_t>(static_cast<size_t>(len), sizeof(buf) - 1)) : std::string();
}

inline const char * nidName(int nid)
{
    return nid == NID_undef ? nullptr : OBJ_nid2ln(nid);
}

// "C = US, O = Let's Encrypt, CN = R3", the form curl's log uses, with UTF-8 kept as UTF-8.
inline std::string nameText(const X509_NAME * name)
{
    if (!name)
        return {};
    BIO * bio = BIO_new(BIO_s_mem());
    X509_NAME_print_ex(bio, name, 0, XN_FLAG_ONELINE & ~ASN1_STRFLGS_ESC_MSB);
    char * data = nullptr;
    long len = BIO_get_mem_data(bio, &data);
    std::string s(data ? data : "", len > 0 ? static_cast<size_t>(len) : 0);
    BIO_free(bio);
    return s;
}

inline std::string generalNameText(const GENERAL_NAME * g, int * kind)
{
    *kind = g->type;
    switch (g->type)
    {
        case GEN_DNS:
        case GEN_EMAIL:
        case GEN_URI:
        {
            const ASN1_IA5STRING * s = g->d.ia5;
            return std::string(reinterpret_cast<const char *>(ASN1_STRING_get0_data(s)), static_cast<size_t>(ASN1_STRING_length(s)));
        }
        case GEN_IPADD:
        {
            const ASN1_OCTET_STRING * s = g->d.ip;
            char buf[INET6_ADDRSTRLEN] = {};
            if (ASN1_STRING_length(s) == 4)
                inet_ntop(AF_INET, ASN1_STRING_get0_data(s), buf, sizeof(buf));
            else if (ASN1_STRING_length(s) == 16)
                inet_ntop(AF_INET6, ASN1_STRING_get0_data(s), buf, sizeof(buf));
            else
                return hex(ASN1_STRING_get0_data(s), static_cast<size_t>(ASN1_STRING_length(s)));
            return buf;
        }
        case GEN_DIRNAME:
            return nameText(g->d.directoryName);
        case GEN_RID:
            return objText(g->d.registeredID, true);
        default:
            return "type " + std::to_string(g->type);
    }
}

inline void uris(const GENERAL_NAMES * names, std::vector<std::string> & out)
{
    for (int i = 0; names && i < sk_GENERAL_NAME_num(names); ++i)
    {
        int kind = 0;
        std::string s = generalNameText(sk_GENERAL_NAME_value(names, i), &kind);
        if (kind == GEN_URI)
            out.push_back(std::move(s));
    }
}

// ---- A certificate -------------------------------------------------------------------------------

inline void certificate(Json & j, X509 * x, bool with_der)
{
    j.beginObject();

    unsigned char * der = nullptr;
    int der_len = i2d_X509(x, &der);
    if (der_len > 0)
    {
        j.field("sha256", sha256Hex(der, static_cast<size_t>(der_len)));
        if (with_der)
            j.field("der", base64(der, static_cast<size_t>(der_len)));
        OPENSSL_free(der);
    }
    unsigned char * spki = nullptr;
    int spki_len = i2d_X509_PUBKEY(X509_get_X509_PUBKEY(x), &spki);
    if (spki_len > 0)
    {
        j.field("spki_sha256", sha256Hex(spki, static_cast<size_t>(spki_len)));
        OPENSSL_free(spki);
    }

    j.field("version", static_cast<int64_t>(X509_get_version(x) + 1));
    if (const ASN1_INTEGER * serial = X509_get0_serialNumber(x))
    {
        BIGNUM * bn = ASN1_INTEGER_to_BN(serial, nullptr);
        if (char * h = bn ? BN_bn2hex(bn) : nullptr)
        {
            j.field("serial", h);
            OPENSSL_free(h);
        }
        BN_free(bn);
    }
    j.field("subject", nameText(X509_get_subject_name(x)));
    j.field("issuer", nameText(X509_get_issuer_name(x)));
    j.field("not_before", asn1Time(X509_get0_notBefore(x)));
    j.field("not_after", asn1Time(X509_get0_notAfter(x)));
    j.key("signature_algorithm").value(nidName(X509_get_signature_nid(x)));
    j.field("self_signed", X509_check_issued(x, x) == X509_V_OK);

    if (EVP_PKEY * key = X509_get0_pubkey(x))
    {
        j.key("key_type").value(EVP_PKEY_get0_type_name(key));
        j.field("key_bits", static_cast<int64_t>(EVP_PKEY_get_bits(key)));
        j.field("key_security_bits", static_cast<int64_t>(EVP_PKEY_get_security_bits(key)));
        char group[80];
        size_t group_len = 0;
        if (EVP_PKEY_get_group_name(key, group, sizeof(group), &group_len) && group_len)
            j.field("key_group", std::string_view(group, group_len));
    }

    // Subject alternative names, by kind.
    std::vector<std::string> san_dns, san_ip, san_other;
    if (auto * names = static_cast<GENERAL_NAMES *>(X509_get_ext_d2i(x, NID_subject_alt_name, nullptr, nullptr)))
    {
        for (int i = 0; i < sk_GENERAL_NAME_num(names); ++i)
        {
            int kind = 0;
            std::string s = generalNameText(sk_GENERAL_NAME_value(names, i), &kind);
            (kind == GEN_DNS ? san_dns : kind == GEN_IPADD ? san_ip : san_other).push_back(kind == GEN_DNS || kind == GEN_IPADD ? s : std::to_string(kind) + ":" + s);
        }
        GENERAL_NAMES_free(names);
    }
    j.stringArray("san_dns", san_dns).stringArray("san_ip", san_ip).stringArray("san_other", san_other);

    uint32_t flags = X509_get_extension_flags(x);
    j.field("key_usage", static_cast<int64_t>(flags & EXFLAG_KUSAGE ? X509_get_key_usage(x) : 0));
    std::vector<std::string> eku;
    if (auto * usages = static_cast<EXTENDED_KEY_USAGE *>(X509_get_ext_d2i(x, NID_ext_key_usage, nullptr, nullptr)))
    {
        for (int i = 0; i < sk_ASN1_OBJECT_num(usages); ++i)
        {
            const ASN1_OBJECT * o = sk_ASN1_OBJECT_value(usages, i);
            int nid = OBJ_obj2nid(o);
            eku.push_back(nid != NID_undef ? OBJ_nid2sn(nid) : objText(o, true));
        }
        sk_ASN1_OBJECT_pop_free(usages, ASN1_OBJECT_free);
    }
    j.stringArray("ext_key_usage", eku);

    if (auto * bc = static_cast<BASIC_CONSTRAINTS *>(X509_get_ext_d2i(x, NID_basic_constraints, nullptr, nullptr)))
    {
        j.field("ca", bc->ca != 0);
        if (bc->pathlen)
            j.field("path_len", static_cast<int64_t>(ASN1_INTEGER_get(bc->pathlen)));
        BASIC_CONSTRAINTS_free(bc);
    }

    std::vector<std::string> policies;
    if (auto * pols = static_cast<CERTIFICATEPOLICIES *>(X509_get_ext_d2i(x, NID_certificate_policies, nullptr, nullptr)))
    {
        for (int i = 0; i < sk_POLICYINFO_num(pols); ++i)
            policies.push_back(objText(sk_POLICYINFO_value(pols, i)->policyid, true));
        CERTIFICATEPOLICIES_free(pols);
    }
    j.stringArray("policies", policies);

    std::vector<std::string> ocsp_urls, ca_issuers_urls, crl_urls;
    if (auto * aia = static_cast<AUTHORITY_INFO_ACCESS *>(X509_get_ext_d2i(x, NID_info_access, nullptr, nullptr)))
    {
        for (int i = 0; i < sk_ACCESS_DESCRIPTION_num(aia); ++i)
        {
            const ACCESS_DESCRIPTION * ad = sk_ACCESS_DESCRIPTION_value(aia, i);
            int kind = 0;
            std::string s = generalNameText(ad->location, &kind);
            int method = OBJ_obj2nid(ad->method);
            if (method == NID_ad_OCSP)
                ocsp_urls.push_back(std::move(s));
            else if (method == NID_ad_ca_issuers)
                ca_issuers_urls.push_back(std::move(s));
        }
        AUTHORITY_INFO_ACCESS_free(aia);
    }
    if (auto * dps = static_cast<CRL_DIST_POINTS *>(X509_get_ext_d2i(x, NID_crl_distribution_points, nullptr, nullptr)))
    {
        for (int i = 0; i < sk_DIST_POINT_num(dps); ++i)
        {
            const DIST_POINT * dp = sk_DIST_POINT_value(dps, i);
            if (dp->distpoint && dp->distpoint->type == 0)
                uris(dp->distpoint->name.fullname, crl_urls);
        }
        CRL_DIST_POINTS_free(dps);
    }
    j.stringArray("ocsp_urls", ocsp_urls).stringArray("ca_issuers_urls", ca_issuers_urls).stringArray("crl_urls", crl_urls);

    if (const ASN1_OCTET_STRING * skid = X509_get0_subject_key_id(x))
        j.field("subject_key_id", hex(ASN1_STRING_get0_data(skid), static_cast<size_t>(ASN1_STRING_length(skid))));
    if (const ASN1_OCTET_STRING * akid = X509_get0_authority_key_id(x))
        j.field("authority_key_id", hex(ASN1_STRING_get0_data(akid), static_cast<size_t>(ASN1_STRING_length(akid))));

    // Every extension present, by OID, critical ones marked - unknown ones included.
    j.key("extensions").beginArray();
    bool must_staple = false;
    for (int i = 0; i < X509_get_ext_count(x); ++i)
    {
        X509_EXTENSION * ext = X509_get_ext(x, i);
        const ASN1_OBJECT * o = X509_EXTENSION_get_object(ext);
        if (OBJ_obj2nid(o) == NID_tlsfeature)
            must_staple = true;
        j.value(objText(o, true) + (X509_EXTENSION_get_critical(ext) ? "!" : ""));
    }
    j.endArray();
    j.field("must_staple", must_staple);
    j.endObject();
}

// ---- A stapled OCSP response -----------------------------------------------------------------------

inline void ocspResponse(Json & j, const unsigned char * p, long len)
{
    j.beginObject();
    j.field("der", base64(p, static_cast<size_t>(len)));
    const unsigned char * q = p;
    OCSP_RESPONSE * resp = d2i_OCSP_RESPONSE(nullptr, &q, len);
    if (!resp)
    {
        j.field("parse_error", true).endObject();
        return;
    }
    j.field("response_status", static_cast<int64_t>(OCSP_response_status(resp)));
    if (OCSP_BASICRESP * basic = OCSP_response_get1_basic(resp))
    {
        j.field("produced_at", asn1Time(OCSP_resp_get0_produced_at(basic)));
        j.field("responses", static_cast<int64_t>(OCSP_resp_count(basic)));
        if (OCSP_SINGLERESP * single = OCSP_resp_get0(basic, 0))
        {
            int reason = -1;
            ASN1_GENERALIZEDTIME *revoked = nullptr, *this_update = nullptr, *next_update = nullptr;
            int status = OCSP_single_get0_status(single, &reason, &revoked, &this_update, &next_update);
            j.field("cert_status", OCSP_cert_status_str(status));
            if (status == V_OCSP_CERTSTATUS_REVOKED)
                j.field("revoked_at", asn1Time(revoked)).field("revocation_reason", static_cast<int64_t>(reason));
            j.field("this_update", asn1Time(this_update));
            j.field("next_update", asn1Time(next_update));
        }
        OCSP_BASICRESP_free(basic);
    }
    OCSP_RESPONSE_free(resp);
    j.endObject();
}

// ---- A TLS connection --------------------------------------------------------------------------------

struct Alert
{
    bool received;   // false: we sent it
    int level;       // 1 warning, 2 fatal
    int description;
};

struct ReceivedExtension
{
    int type;
    int length;
};

// What the handshake left in `ssl`: the negotiated parameters, the server's chain as sent, the
// chain as verified, the stapled OCSP response and the SCTs from all three sources. `complete`
// says whether the handshake finished; otherwise this is what there was at the fatal alert.
inline void tlsConnection(Json & j, SSL * ssl, bool complete, const std::vector<Alert> & alerts,
                          const std::vector<ReceivedExtension> & extensions, bool with_der)
{
    j.field("complete", complete);
    j.key("version").value(SSL_get_version(ssl));
    if (const SSL_CIPHER * c = SSL_get_current_cipher(ssl))
    {
        j.key("cipher").value(SSL_CIPHER_get_name(c));
        j.key("cipher_iana").value(SSL_CIPHER_standard_name(c));
        j.field("cipher_bits", static_cast<int64_t>(SSL_CIPHER_get_bits(c, nullptr)));
    }
    j.key("group").value(SSL_get0_group_name(ssl));
    EVP_PKEY * tmp = nullptr;
    if (SSL_get_peer_tmp_key(ssl, &tmp) && tmp)
    {
        j.key("peer_tmp_key_type").value(EVP_PKEY_get0_type_name(tmp));
        j.field("peer_tmp_key_bits", static_cast<int64_t>(EVP_PKEY_get_bits(tmp)));
        EVP_PKEY_free(tmp);
    }
    const char * sig_name = nullptr;
    if (SSL_get0_peer_signature_name(ssl, &sig_name))
        j.key("peer_signature").value(sig_name);
    int sig_digest = NID_undef;
    if (SSL_get_peer_signature_nid(ssl, &sig_digest))
        j.key("peer_signature_digest").value(OBJ_nid2sn(sig_digest));
    const unsigned char * alpn = nullptr;
    unsigned alpn_len = 0;
    SSL_get0_alpn_selected(ssl, &alpn, &alpn_len);
    if (alpn_len)
        j.field("alpn", std::string_view(reinterpret_cast<const char *>(alpn), alpn_len));
    j.key("sni").value(SSL_get_servername(ssl, TLSEXT_NAMETYPE_host_name));
    j.field("session_reused", SSL_session_reused(ssl) != 0);
    long verify = SSL_get_verify_result(ssl);
    j.field("verify_result", static_cast<int64_t>(verify));
    if (verify != X509_V_OK)
        j.field("verify_error", X509_verify_cert_error_string(verify));

    j.key("alerts").beginArray();
    for (const auto & a : alerts)
        j.beginObject().field("received", a.received).field("level", static_cast<int64_t>(a.level))
            .field("description", static_cast<int64_t>(a.description))
            .key("text").value(SSL_alert_desc_string_long(a.description)).endObject();
    j.endArray();

    j.key("server_extensions").beginArray();
    for (const auto & e : extensions)
        j.beginObject().field("type", static_cast<int64_t>(e.type)).field("length", static_cast<int64_t>(e.length)).endObject();
    j.endArray();

    j.key("chain").beginArray();
    if (STACK_OF(X509) * chain = SSL_get_peer_cert_chain(ssl))
        for (int i = 0; i < sk_X509_num(chain); ++i)
            certificate(j, sk_X509_value(chain, i), with_der);
    j.endArray();

    // The path verification built, which ends at the trust anchor in the CA store - usually a
    // root the server did not send.
    j.key("verified_chain").beginArray();
    if (STACK_OF(X509) * verified = SSL_get0_verified_chain(ssl))
        for (int i = 0; i < sk_X509_num(verified); ++i)
        {
            X509 * x = sk_X509_value(verified, i);
            unsigned char md[EVP_MAX_MD_SIZE];
            unsigned len = 0;
            X509_digest(x, EVP_sha256(), md, &len);
            j.beginObject().field("sha256", hex(md, len)).field("subject", nameText(X509_get_subject_name(x))).endObject();
        }
    j.endArray();

    const unsigned char * ocsp = nullptr;
    long ocsp_len = SSL_get_tlsext_status_ocsp_resp(ssl, &ocsp);
    j.key("ocsp");
    if (ocsp && ocsp_len > 0)
        ocspResponse(j, ocsp, ocsp_len);
    else
        j.null();

    j.key("scts").beginArray();
    if (const STACK_OF(SCT) * scts = SSL_get0_peer_scts(ssl))
        for (int i = 0; i < sk_SCT_num(scts); ++i)
        {
            const SCT * sct = sk_SCT_value(scts, i);
            unsigned char * log_id = nullptr;
            size_t log_id_len = SCT_get0_log_id(sct, &log_id);
            int source = SCT_get_source(sct);
            j.beginObject()
                .field("source", source == SCT_SOURCE_X509V3_EXTENSION ? "certificate" : source == SCT_SOURCE_TLS_EXTENSION ? "tls" : source == SCT_SOURCE_OCSP_STAPLED_RESPONSE ? "ocsp" : "unknown")
                .field("version", static_cast<int64_t>(SCT_get_version(sct)))
                .field("log_id", base64(log_id, log_id_len))
                .field("timestamp_ms", static_cast<uint64_t>(SCT_get_timestamp(sct)))
                .key("signature").value(nidName(SCT_get_signature_nid(sct)))
                .endObject();
        }
    j.endArray();
}

} // namespace metadata

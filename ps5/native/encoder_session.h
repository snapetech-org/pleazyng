// SPDX-License-Identifier: GPL-3.0-or-later
#pragma once
#include <stddef.h>
#include <string.h>
#include <strings.h>

#define PLZ_SESSION_CAP 128

static inline int plz_hex_digit(unsigned char c) {
    if (c >= '0' && c <= '9') return c - '0';
    if (c >= 'a' && c <= 'f') return c - 'a' + 10;
    if (c >= 'A' && c <= 'F') return c - 'A' + 10;
    return -1;
}

// Return 1 for one nonempty value, 0 for absence and -1 for ambiguity.
// A failed parse must never yield a usable prefix of a session ID.
static inline int plz_query_value(const char *url, const char *key, char *out, size_t cap) {
    const char *p = strpbrk(url, "?#");
    if (!cap) return -1;
    out[0] = 0;
    size_t n = 0, key_len = strlen(key);
    while (p && *p != '#') {
        ++p;
        const char *end = p + strcspn(p, "&#");
        if ((size_t)(end-p) >= key_len && !strncasecmp(p,key,key_len) &&
            (p+key_len == end || p[key_len] == '=')) {
            if (n || p+key_len == end) goto invalid;
            for (p += key_len+1; p < end; ++p) {
                unsigned char c = (unsigned char)*p;
                if (c == '%') {
                    if (end-p < 3) goto invalid;
                    int a = plz_hex_digit(p[1]), b = plz_hex_digit(p[2]);
                    if (a < 0 || b < 0) goto invalid;
                    c = (unsigned char)(16*a+b);
                    p += 2;
                } else if (c == '+') c = ' ';
                if (c < 32 || c == 127 || n+1 >= cap) goto invalid;
                out[n++] = (char)c;
            }
            if (!n) goto invalid;
        }
        p = *end ? end : NULL;
    }
    out[n] = 0;
    return n ? 1 : 0;
invalid:
    out[0] = 0;
    return -1;
}

// Build only a relative API path. The provider owns routing and credentials.
static inline int plz_encoder_path(char *out, size_t cap, const char *prefix,
                                   const char *value, const char *second, const char *session) {
    static const char digits[] = "0123456789ABCDEF";
    const char *parts[] = {prefix,value,second,session};
    size_t n = 0;
    if (!cap) return 0;
    for (int i=0; i<4 && parts[i]; ++i) {
        const unsigned char *s = (const unsigned char *)parts[i];
        if (!*s) goto invalid;
        for (; *s; ++s) {
            unsigned char c = *s;
            if (c < 32 || c == 127) goto invalid;
            if (!(i&1) || (c >= 'a' && c <= 'z') || (c >= 'A' && c <= 'Z') ||
                (c >= '0' && c <= '9') || strchr("-._~",c)) {
                if (n+1 >= cap) goto invalid;
                out[n++] = (char)c;
            } else {
                if (n+3 >= cap) goto invalid;
                out[n++] = '%';
                out[n++] = digits[c>>4];
                out[n++] = digits[c&15];
            }
        }
    }
    out[n] = 0;
    return 1;
invalid:
    out[0] = 0;
    return 0;
}

static inline int plz_stop_encoding(char *out, size_t cap, const char *device, const char *session) {
    if (!device || !session) return 0;
    return plz_encoder_path(out,cap,"/Videos/ActiveEncodings?deviceId=",device,"&playSessionId=",session);
}

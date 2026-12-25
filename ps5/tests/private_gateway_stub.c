// SPDX-License-Identifier: GPL-3.0-or-later
// Standalone evo_net fixtures do not link the native PS5 Hub implementation.
#include <stddef.h>

int pleazyng_private_gateway_route(const char *url, char *mapped, size_t mapped_size,
                                   char *token, size_t token_size, char *ca, size_t ca_size) {
    (void)url;
    (void)mapped;
    (void)mapped_size;
    (void)token;
    (void)token_size;
    (void)ca;
    (void)ca_size;
    return 0;
}

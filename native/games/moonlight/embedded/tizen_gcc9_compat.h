/* Samsung's Tizen x64 SDK pins GCC 9, before this AVX2 intrinsic was added. */
#if defined(__GNUC__) && !defined(__clang__) && (__GNUC__ < 10) && (defined(__i386__) || defined(__x86_64__))
#include <immintrin.h>

#ifndef _mm256_loadu2_m128i
#define _mm256_loadu2_m128i(hiaddr, loaddr) \
    _mm256_inserti128_si256(_mm256_castsi128_si256(_mm_loadu_si128((loaddr))), _mm_loadu_si128((hiaddr)), 1)
#endif
#endif

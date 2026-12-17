/***********************************************************************
 *
 * PROJECT:      PC GEOS
 * MODULE:       NfsProbe
 * FILE:         stdint.h
 *
 * DESCRIPTION:
 *      Fixed-size types for unfs4. Found before $(WATCOM)/h/stdint.h.
 *
 *      uint64_t is signed here on purpose: Watcom writes the CodeView
 *      type of "unsigned long long" as 0x71, which glue rejects
 *      ("unsupported special type 71"); "long long" is 0x70, which
 *      glue takes. unfs4 keeps sizes and offsets in uint64_t, and
 *      they stay far below 2^63. Swat shows these fields as char.
 *
 ***********************************************************************/
#ifndef _NFSPROBE_STDINT_H_
#define _NFSPROBE_STDINT_H_

/* Watcom's guard: <sys/types.h> then does not define them again. */
#define _EXACT_WIDTH_INTS

typedef signed char     int8_t;
typedef unsigned char   uint8_t;
typedef short           int16_t;
typedef unsigned short  uint16_t;
typedef long            int32_t;
typedef unsigned long   uint32_t;
typedef long long       int64_t;
typedef long long       uint64_t;

#endif /* _NFSPROBE_STDINT_H_ */

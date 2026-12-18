/***********************************************************************
 *
 * PROJECT:      PC GEOS
 * MODULE:       NfsLib
 * FILE:         ps2iop-compat.h
 *
 * AUTHOR:       OpenCode/Thomas Hass, Dec 2026
 *
 * DESCRIPTION:
 *      The PC/GEOS platform layer for unfs4.
 *
 *      unfs4.c and unfs4.h come unchanged from
 *      https://github.com/sahlberg/unfs4, commit 64ae060 (2026-12-16).
 *      With _IOP defined, unfs4.c includes this file instead of the
 *      POSIX socket headers, so the file must have this name.
 *
 *      The socket calls go to NfsSocket, NfsConnect, NfsRead,
 *      NfsWrite and NfsClose (nfslib.goc, GEOS socket library). They
 *      work on the socket of the volume being served (nfsCurVol);
 *      only the worker thread calls them, so the descriptor is
 *      always 1. Memory comes from movable GEOS blocks, locked when
 *      allocated (NfsAlloc, NfsFree), not from malloc. NfsLibCall
 *      keeps the block of a connection locked only during a request.
 *
 ***********************************************************************/
#ifndef _PS2IOP_COMPAT_H_
#define _PS2IOP_COMPAT_H_

#include <geos.h>
#include <stdint.h>
#include <fcntl.h>              /* O_CREAT, O_EXCL: same as unfs4.c sees */

#define AF_INET         2
#define SOCK_STREAM     1

struct sockaddr {
    uint16_t    sa_family;
    uint8_t     sa_data[14];
};

struct sockaddr_in {
    uint16_t    sin_family;
    uint16_t    sin_port;       /* network byte order */
    uint8_t     sin_addr[4];    /* network byte order */
    uint8_t     sin_zero[8];
};

#define htons(x)        ((uint16_t)(((uint16_t)(x) << 8) | ((uint16_t)(x) >> 8)))

int NfsSocket(void);
int NfsConnect(struct sockaddr_in *sin);
int NfsRead(void *buf, int len);
int NfsWrite(const void *buf, int len);
int NfsClose(void);
void *NfsAlloc(word size);
void NfsFree(void *ptr);

#define socket(d, t, p)         NfsSocket()
#define connect(fd, sa, len)    NfsConnect((struct sockaddr_in *)(sa))
#define read(fd, buf, len)      NfsRead(buf, len)
#define write(fd, buf, len)     NfsWrite(buf, len)
#define close(fd)               NfsClose()

/* The host picks the local port. The export must have "insecure". */
#define bind(fd, sa, len)       0
#define rand()                  0
#undef  errno
#define errno                   0
#ifndef EADDRINUSE
#define EADDRINUSE              1
#endif

#define malloc(size)            NfsAlloc(size)
#define calloc(n, size)         NfsAlloc((n) * (size))
#define free(ptr)               NfsFree(ptr)

#endif /* _PS2IOP_COMPAT_H_ */

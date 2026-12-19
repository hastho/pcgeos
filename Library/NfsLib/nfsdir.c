/***********************************************************************
 *
 * PROJECT:      PC GEOS
 * MODULE:       NfsLib
 * FILE:         nfsdir.c
 *
 * AUTHOR:       OpenCode/Thomas Hass, Dec 2026
 *
 * DESCRIPTION:
 *      Directories: listings of the server's directories as GEOS sees
 *      them (names, GEOS headers), directory IDs and path lookup.
 *      See nfslib.h for the naming rules.
 *
 *      A listing is a chain of movable blocks of at most 6 kbytes: a
 *      NfsListingHeader, then the entries (NfsEntry plus the server
 *      name). NfsListingNext walks it with one block locked. A few
 *      listings are kept, so a FileEnum followed by a lookup for each
 *      file reads the directory only once.
 *
 *      The tables below are a movable block too, locked only during a
 *      request (NfsDirBegin). The paths they keep are chunks of one
 *      LMem block, as long as they need to be (NfsStrSet).
 *
 *      Code resources: request state and IDs (nfsdir_TEXT), names
 *      (nfsname_TEXT), listings and path lookup (nfslist_TEXT), server changes
 *      (nfswatch_TEXT). Watcom can't select its default segment
 *      (nfsdir_TEXT) again: glue then gets two segments of that name.
 *
 ***********************************************************************/
#include <geos.h>
#include <heap.h>
#include <timer.h>
#include <localize.h>
#include <lmem.h>
#include <string.h>
#include "nfslib.h"

/* Listings younger than this are used again (ticks).
 * ATTENTION: changes made on the server show only after that. The
 * upgrade path is to compare the directory's change time (one GETATTR)
 * as the host file system does. */
#define NFS_LISTING_AGE     (3 * 60)
#define NFS_LISTINGS        4

/* Remembered directories (ID -> path). ATTENTION: a thread whose
 * current directory was pushed out gets ERROR_PATH_NOT_FOUND for
 * relative paths; NFS_DIRS must be larger than the number of current
 * directories in use. */
#define NFS_DIRS            48

#define DIRNAME_FILE        "@DIRNAME.000"
#define DIRNAME_FILE_LOWER  "@dirname.000"

typedef struct {
    MemHandle   NLS_block;          /* 0 if free */
    word        NLS_vol;
    dword       NLS_dirId;
    dword       NLS_built;
    word        NLS_refs;           /* users (enumerations, lookups) */
} NfsListingSlot;

typedef struct {
    dword   ND_id;
    dword   ND_used;                /* nfsClock at last use, 0 if free */
    word    ND_vol;
    ChunkHandle ND_rel;             /* 0 if free */
} NfsDir;

/*
 * Changes made on the server by other clients (see NfsPollChanges).
 * The directories GEOS enumerates are watched (the most recently used
 * NFS_WATCHES); a poll compares each with what it saw last time.
 */
#define NFS_WATCHES         6
#define NFS_CHANGES         32      /* ATTENTION: more are dropped */

typedef struct {
    dword   NS_id;                  /* (the server name decides it) */
    dword   NS_size;
    word    NS_date;
    word    NS_time;
    byte    NS_attrs;
} NfsSeen;

/* ATTENTION: a watch sees only the first entries of a directory (one
 * block of NfsSeen); changes beyond are not reported, and an entry that
 * moves across this limit shows as deleted or new */
#define NFS_SEEN_MAX        (8000 / sizeof(NfsSeen))

typedef struct {
    word        NW_vol;
    dword       NW_dirId;           /* 0 if the slot is free */
    dword       NW_used;            /* nfsClock at last enumeration */
    Boolean     NW_resync;          /* GEOS changed it: take the new
                                     * state without reporting it */
    MemHandle   NW_seen;            /* NW_count NfsSeen */
    word        NW_count;
    ChunkHandle NW_rel;
} NfsWatch;

typedef struct {
    NfsWatch        DS_watches[NFS_WATCHES];
    NfsChange       DS_changes[NFS_CHANGES];
    NfsListingSlot  DS_listings[NFS_LISTINGS];
    NfsDir          DS_dirs[NFS_DIRS];
    byte            DS_header[NFS_HEADER_SIZE + 2];
    char            DS_path[NFS_MAX_PATH];
    char            DS_rel[NFS_MAX_REL + 1 + 13];
} NfsDirState;

static MemHandle nfsDirBlock;       /* NfsDirState */
static NfsDirState *nfsD;           /* locked during a request */
static MemHandle nfsStrBlock;       /* LMem block of the kept paths */
static word nfsChangeHead, nfsChangeCount;
static dword nfsClock;

/***********************************************************************
 *      Small helpers
 ***********************************************************************/
static word
NfsGet16(const byte *p)
{
    return p[0] | ((word)p[1] << 8);
}

/* Append "/name" to parent (or just name for the root) into dst.
 * ERROR_PATH_TOO_LONG if the result does not fit NFS_MAX_REL. */
word
NfsJoin(char *dst, const char *parent, const char *name)
{
    word pl = strlen(parent), nl = strlen(name);

    if (pl + nl + 1 > NFS_MAX_REL) {
        return ERROR_PATH_TOO_LONG;
    }
    if (dst != parent) {
        strcpy(dst, parent);
    }
    if (pl) {
        dst[pl++] = '/';
    }
    strcpy(dst + pl, name);
    return 0;
}

static char
NfsUpper(char c)
{
    return (c >= 'a' && c <= 'z') ? c - 'a' + 'A' : c;
}

/* The file with the GEOS header of a directory.
 * ATTENTION: only in the case of new names, also with
 * NFS_NAMES_ANY_CASE. */
const char *
NfsDirFile(word vol)
{
    NfsNameFlags flags = nfsVolumes[vol].NV_flags;

    return (flags & NFS_NAMES_DOS) && (flags & NFS_NAMES_LOWER) ?
           DIRNAME_FILE_LOWER : DIRNAME_FILE;
}

static Boolean
NfsIsAlnum(char c)
{
    return (c >= '0' && c <= '9') || (c >= 'A' && c <= 'Z') ||
           (c >= 'a' && c <= 'z');
}

static Boolean
NfsIsDosChar(char c)
{
    return NfsIsAlnum(c) || (c && strchr("!#$%&'()-@^_`{}~", c) != NULL);
}

/* FNV-1a of a string, with an extra seed */
static dword
NfsFnv(const char *s, dword seed)
{
    dword h = 0x811c9dc5UL ^ seed;

    while (*s) {
        h ^= (byte)*s++;
        h *= 0x01000193UL;
    }
    return h;
}

/* Six hex digits of a hash of the server name */
static void
NfsHash6(const char *host, char *out)
{
    dword h = NfsFnv(host, 0);
    int i;

    h ^= h >> 24;
    for (i = 5; i >= 0; i--) {
        out[i] = "0123456789ABCDEF"[(word)h & 0xf];
        h >>= 4;
    }
    out[6] = 0;
}

/***********************************************************************
 *      State of a request, kept paths
 ***********************************************************************/
/* Lock the tables for a request; ERROR_INSUFFICIENT_MEMORY if none */
word
NfsDirBegin(void)
{
    if (nfsDirBlock == NullHandle) {
        nfsDirBlock = MemAlloc(sizeof(NfsDirState), HF_SWAPABLE,
                               HAF_ZERO_INIT);
        nfsStrBlock = MemAllocLMem(LMEM_TYPE_GENERAL, 0);
    }
    if (nfsDirBlock == NullHandle) {
        return ERROR_INSUFFICIENT_MEMORY;
    }
    nfsD = MemLock(nfsDirBlock);
    return 0;
}

void
NfsDirEnd(void)
{
    MemUnlock(nfsDirBlock);
    nfsD = NULL;
}

/*
 * Store path s in chunk ch (0 = a new chunk); returns the chunk.
 * ATTENTION: the LMem block has no LMF_RETURN_ERRORS: as for most GEOS
 * heaps, the kernel finds the memory or stops with a fatal error.
 */
ChunkHandle
NfsStrSet(ChunkHandle ch, const char *s)
{
    word size = strlen(s) + 1;

    MemLock(nfsStrBlock);
    if (ch == 0) {
        ch = LMemAlloc(nfsStrBlock, size);
    } else {
        LMemReAllocHandles(nfsStrBlock, ch, size);
    }
    strcpy(LMemDerefHandles(nfsStrBlock, ch), s);
    MemUnlock(nfsStrBlock);
    return ch;
}

/* Copy path ch to buf (NFS_MAX_REL + 1 chars) */
void
NfsStrGet(ChunkHandle ch, char *buf)
{
    MemLock(nfsStrBlock);
    strcpy(buf, LMemDerefHandles(nfsStrBlock, ch));
    MemUnlock(nfsStrBlock);
}

void
NfsStrFree(ChunkHandle ch)
{
    if (ch) {
        MemLock(nfsStrBlock);
        LMemFreeHandles(nfsStrBlock, ch);
        MemUnlock(nfsStrBlock);
    }
}

/* Is path ch rel or below it? len = strlen(rel) */
static Boolean
NfsStrIsBelow(ChunkHandle ch, const char *rel, word len)
{
    const char *s;
    Boolean below;

    MemLock(nfsStrBlock);
    s = LMemDerefHandles(nfsStrBlock, ch);
    below = strncmp(s, rel, len) == 0 && (s[len] == 0 || s[len] == '/');
    MemUnlock(nfsStrBlock);
    return below;
}

/***********************************************************************
 *      IDs and remembered directories
 ***********************************************************************/
dword
NfsIdFor(word vol, const char *rel)
{
    dword h;

    if (!*rel) {
        return NFS_ROOT_ID(vol);
    }
    /* Exact bytes: NFS names are case-sensitive */
    h = NfsFnv(rel, (dword)vol * 0x9e3779b1UL);
    if ((word)(h >> 16) == NFS_ROOT_ID_HIGH && (word)h < NFS_MAX_VOLUMES) {
        h ^= 0x80000000UL;          /* never a root ID */
    }
    return h ? h : 1;
}

void
NfsRememberDir(word vol, dword id, const char *rel)
{
    NfsDir *d, *slot;
    word i;

    if (!*rel) {
        return;                     /* the root needs no entry */
    }
    d = nfsD->DS_dirs;
    slot = d;
    for (i = 0; i < NFS_DIRS; i++) {
        if (d[i].ND_used && d[i].ND_id == id && d[i].ND_vol == vol) {
            slot = &d[i];
            break;
        }
        if (d[i].ND_used < slot->ND_used) {
            slot = &d[i];           /* free, or least recently used */
        }
    }
    slot->ND_id = id;
    slot->ND_vol = vol;
    slot->ND_used = ++nfsClock;
    slot->ND_rel = NfsStrSet(slot->ND_rel, rel);
}

/* Path of a directory from its ID: ERROR_PATH_NOT_FOUND if unknown */
word
NfsDirRel(word vol, dword id, char *rel)
{
    NfsDir *d;
    word i, err = ERROR_PATH_NOT_FOUND;

    if (id == 0 || id == NFS_ROOT_ID(vol)) {
        rel[0] = 0;
        return 0;
    }
    d = nfsD->DS_dirs;
    for (i = 0; i < NFS_DIRS; i++) {
        if (d[i].ND_used && d[i].ND_id == id && d[i].ND_vol == vol) {
            NfsStrGet(d[i].ND_rel, rel);
            d[i].ND_used = ++nfsClock;
            err = 0;
            break;
        }
    }
    return err;
}

/***********************************************************************
 *      Names
 ***********************************************************************/
#pragma code_seg("nfsname_TEXT")

/*
 * Server names are bytes; nothing tells their character set. Samba and
 * Linux programs write UTF-8, mars_nwe and old Samba versions the code page
 * of DOS, also in the same directory. So each name is taken as UTF-8 if it
 * is valid UTF-8, else as DOS code page: German umlauts in a DOS code page
 * are never valid UTF-8. New names are UTF-8, or with
 * NFS_NAMES_CODE_PAGE in the DOS code page.
 */
static const word nfsUnicode[0x80] = {  /* GEOS characters from 0x80 on */
#include <Internal/geosUnicode.h>
};

/* Character beyond ASCII at s and its length; 0 if it isn't valid UTF-8,
 * 0xfffd for those beyond 0xffff */
static word
NfsUtf8Char(const char *s, word *len)
{
    byte c = *s;
    dword code;
    word i, more;

    if (c >= 0xc2 && c <= 0xdf) {
        more = 1;
        code = c & 0x1f;
    } else if (c >= 0xe0 && c <= 0xef) {
        more = 2;
        code = c & 0x0f;
    } else if (c >= 0xf0 && c <= 0xf4) {
        more = 3;
        code = c & 0x07;
    } else {
        return 0;
    }
    for (i = 1; i <= more; i++) {
        c = s[i];
        if ((c & 0xc0) != 0x80) {
            return 0;
        }
        code = (code << 6) | (c & 0x3f);
    }
    /* Longer than needed, or half of a UTF-16 pair */
    if ((more == 2 && (code < 0x800 || (code >= 0xd800 && code < 0xe000))) ||
        (more == 3 && (code < 0x10000UL || code > 0x10ffffUL))) {
        return 0;
    }
    *len = more + 1;
    return more == 3 ? 0xfffd : (word)code;
}

/* Has a name characters beyond ASCII, all of them valid UTF-8? */
static Boolean
NfsIsUtf8(const char *s)
{
    Boolean found = FALSE;
    word len;

    while (*s) {
        len = 1;
        if (*s & 0x80) {
            if (NfsUtf8Char(s, &len) == 0) {
                return FALSE;
            }
            found = TRUE;
        }
        s += len;
    }
    return found;
}

/* GEOS character of a Unicode character beyond ASCII, 0 if none.
 * ATTENTION: a letter with a separate accent (macOS writes such names) is
 * not put together. */
static byte
NfsFromUnicode(word code)
{
    word i;

    for (i = 0; i < 0x80; i++) {
        if (nfsUnicode[i] == code) {
            return (byte)(0x80 + i);
        }
    }
    return 0;
}

/* Character of the DOS code page for a GEOS character beyond ASCII, 0 if
 * none */
static byte
NfsToCodePage(byte c)
{
    byte d = (byte)LocalGeosToDosChar(c, 0);

    return d >= 0x80 ? d : 0;
}

/* GEOS name of a server name, uncut. Returns TRUE if a character had
 * no GEOS equivalent (shown as '_'). */
static Boolean
NfsDecodeName(const char *host, char *out, word outSize)
{
    Boolean lossy = FALSE, utf8 = NfsIsUtf8(host);
    word n = 0, len;
    byte c, v;
    int k;

    while ((c = *host) != 0 && n < outSize - 1) {
        len = 1;
        if (c == '%' && host[1] && host[2]) {
            v = 0;
            for (k = 1; k <= 2; k++) {
                c = NfsUpper(host[k]);
                if (c >= '0' && c <= '9') {
                    v = (v << 4) | (c - '0');
                } else if (c >= 'A' && c <= 'F') {
                    v = (v << 4) | (c - 'A' + 10);
                } else {
                    break;
                }
            }
            if (k == 3 && v) {
                out[n++] = v;
                host += 3;
                continue;
            }
            c = '%';
        } else if (c >= 0x80) {
            c = utf8 ? NfsFromUnicode(NfsUtf8Char(host, &len)) :
                (byte)LocalDosToGeosChar(c, 0);
        } else if (c < ' ' || c == 0x7f || c == '\\') {
            c = 0;
        }
        if (c == 0) {
            c = '_';
            lossy = TRUE;
        }
        out[n++] = c;
        host += len;
    }
    out[n] = 0;
    return lossy;
}

/* A GEOS name to the case of new names in a volume with NFS_NAMES_DOS */
static void
NfsSetCase(word vol, char *geosName)
{
    if (nfsVolumes[vol].NV_flags & NFS_NAMES_LOWER) {
        LocalDowncaseString(geosName, 0);
    } else {
        LocalUpcaseString(geosName, 0);
    }
}

/* Is a server name hidden, because it isn't in the case of new names? */
static Boolean
NfsIsHidden(word vol, const char *host)
{
    char name[256], cased[256];

    if ((nfsVolumes[vol].NV_flags & (NFS_NAMES_DOS | NFS_NAMES_ANY_CASE)) !=
        NFS_NAMES_DOS) {
        return FALSE;
    }
    NfsDecodeName(host, name, sizeof(name));
    strcpy(cased, name);
    NfsSetCase(vol, cased);
    return strcmp(name, cased) != 0;
}

/* Cut a name to 32 chars: base + "~HHHHHH" + extension */
static void
NfsShortenName(const char *name, const char *host, char *out)
{
    const char *dot = strrchr(name, '.');
    word len = strlen(name), extLen = 0, room;
    char tag[8];

    if (dot && dot > name && len - (dot - name) <= 5) {
        extLen = len - (dot - name);
    }
    tag[0] = '~';
    NfsHash6(host, tag + 1);
    room = NFS_LONGNAME - 7 - extLen;
    if (len - extLen < room) {
        room = len - extLen;
    }
    memcpy(out, name, room);
    strcpy(out + room, tag);
    strcpy(out + room + 7, name + len - extLen);
}

/* 8.3 name (space-padded, no dot) of a name, FALSE if it isn't one */
static Boolean
NfsToDosName(const char *name, char *out)
{
    const char *dot = strchr(name, '.');
    const char *p;
    word baseLen = dot ? dot - name : strlen(name);
    word extLen = dot ? strlen(dot + 1) : 0;

    memset(out, ' ', NFS_DOSNAME);
    if (baseLen == 0 || baseLen > 8 || extLen > 3 ||
        (dot && (extLen == 0 || strchr(dot + 1, '.')))) {
        return FALSE;
    }
    for (p = name; *p; p++) {
        if (p != dot && !NfsIsDosChar(*p)) {
            return FALSE;
        }
    }
    for (p = name; p < name + baseLen; p++) {
        out[p - name] = NfsUpper(*p);
    }
    for (p = dot ? dot + 1 : p; dot && *p; p++) {
        out[8 + (p - dot - 1)] = NfsUpper(*p);
    }
    return TRUE;
}

/* "X~HHHHHH.EXT" for names that aren't valid 8.3 names */
static void
NfsHashedDosName(const char *host, char *out)
{
    const char *dot = strrchr(host, '.');
    const char *p;
    char first = '_';
    word n = 0;

    memset(out, ' ', NFS_DOSNAME);
    for (p = host; *p && p != dot; p++) {
        if (NfsIsAlnum(*p)) {
            first = NfsUpper(*p);
            break;
        }
    }
    out[0] = first;
    out[1] = '~';
    NfsHash6(host, out + 2);        /* overwrites out[8] with the null */
    out[8] = ' ';
    for (p = dot ? dot + 1 : ""; *p && n < 3; p++) {
        if (NfsIsDosChar(*p) && *p != '%' && *p != '~') {
            out[8 + n++] = NfsUpper(*p);
        }
    }
}

/* DOS name of a server name: itself if it is a valid 8.3 name */
void
NfsDosNameOf(const char *host, char *out)
{
    if (!NfsToDosName(host, out)) {
        NfsHashedDosName(host, out);
    }
}

/* NfsEncodeName: characters beyond ASCII in the DOS code page or in
 * UTF-8; as "%XX" if it doesn't have them, or if ascii is TRUE */
static void
NfsEncode(const char *geosName, char *out, Boolean codePage, Boolean ascii)
{
    const char *p;
    byte c, d;
    word code;

    for (p = geosName; (c = *p) != 0; p++) {
        if (c >= 0x80 && !ascii) {
            if (codePage) {
                if ((d = NfsToCodePage(c)) != 0) {
                    *out++ = d;
                    continue;
                }
            } else if ((code = nfsUnicode[c - 0x80]) != 0) {
                if (code < 0x800) {
                    *out++ = 0xc0 | (code >> 6);
                } else {
                    *out++ = 0xe0 | (code >> 12);
                    *out++ = 0x80 | ((code >> 6) & 0x3f);
                }
                *out++ = 0x80 | (code & 0x3f);
                continue;
            }
        }
        if (c < ' ' || c >= 0x7f || strchr("\\/:*?\"<>|%", c) ||
            (p == geosName && c == '.') ||
            (p[1] == 0 && (c == '.' || c == ' '))) {
            *out++ = '%';
            *out++ = "0123456789ABCDEF"[c >> 4];
            *out++ = "0123456789ABCDEF"[c & 0xf];
        } else {
            *out++ = c;
        }
    }
    *out = 0;
}

/* Server name for a GEOS name: "%XX" for the characters the server or
 * other clients can't take, a leading '.' (hidden), a trailing '.' or
 * ' ' (Windows), and those the character set of new names doesn't have.
 * out needs 3 * length + 1 chars. */
static void
NfsEncodeName(word vol, const char *geosName, char *out)
{
    Boolean codePage = (nfsVolumes[vol].NV_flags & NFS_NAMES_CODE_PAGE) != 0;

    NfsEncode(geosName, out, codePage, FALSE);
    if (codePage && NfsIsUtf8(out)) {
        NfsEncode(geosName, out, TRUE, TRUE);   /* it would be read as UTF-8 */
    }
}

/* Are two server names the same, if case doesn't count for ASCII
 * letters? (Other bytes: the character set isn't known.) */
static Boolean
NfsSameHost(const char *a, const char *b)
{
    while (*a && NfsUpper(*a) == NfsUpper(*b)) {
        a++;
        b++;
    }
    return *a == *b;
}

/* Does listing mh have an item with this GEOS name (if not NULL) or
 * server name? Case counts not; the item with server name self (if not
 * NULL) is left out. */
static Boolean
NfsNameTaken(MemHandle mh, const char *geosName, const char *host,
             const char *self)
{
    NfsEntry *e;

    for (e = NfsListingNext(&mh, NULL); e; e = NfsListingNext(&mh, e)) {
        if (self && strcmp(NFS_ENTRY_NAME(e), self) == 0) {
            continue;
        }
        if ((geosName &&
             LocalCmpStringsNoCase(e->NE_longName, geosName, 0) == 0) ||
            NfsSameHost(NFS_ENTRY_NAME(e), host)) {
            MemUnlock(mh);
            return TRUE;
        }
    }
    return FALSE;
}

/* Is it an 8.3 name? Also with characters that the DOS code page has */
static Boolean
NfsIsShortName(const char *name)
{
    char ascii[NFS_LONGNAME + 1], dos[NFS_DOSNAME];
    word i;

    for (i = 0; name[i]; i++) {
        ascii[i] = !(name[i] & 0x80) ? name[i] :
                   NfsToCodePage(name[i]) ? 'X' : ' ';
    }
    ascii[i] = 0;
    return NfsToDosName(ascii, dos);
}

/*
 * 8.3 server name that the DOS drivers give a GEOS name which isn't an
 * 8.3 name (DOSVirtGenerateDosName): the first 8 characters, '_' for
 * those DOS doesn't take (and for '%', see NfsEncodeName), and the first
 * free extension from .000 on.
 */
static word
NfsGenerateDosName(word vol, MemHandle mh, const char *geosName,
                   const char *self, char *host)
{
    char base[8 + 1];
    char *ext;
    word i;
    byte c;

    for (i = 0; i < 8 && (c = geosName[i]) != 0; i++) {
        base[i] = (c & 0x80 ? NfsToCodePage(c) != 0 :
                   NfsIsDosChar(c) && c != '%') ? c : '_';
    }
    base[i] = 0;
    NfsSetCase(vol, base);
    NfsEncodeName(vol, base, host);
    ext = host + strlen(host);
    strcpy(ext, ".000");
    for (i = 0; i < 1000; i++) {
        ext[1] = '0' + i / 100;
        ext[2] = '0' + i / 10 % 10;
        ext[3] = '0' + i % 10;
        if (!NfsNameTaken(mh, NULL, host, self) &&
            !NfsSameHost(host, DIRNAME_FILE)) {
            return 0;
        }
    }
    return ERROR_CANNOT_MAP_NAME;
}

/*
 * Server name for a new GEOS name in directory parentRel. native: a file
 * without GEOS header, which can't keep another name than its server
 * name. self: server name of the item that gets the new name (it stays
 * in the same directory), or NULL.
 * ERROR_FILE_EXISTS if a file there has that GEOS or server name.
 */
word
NfsMakeHostName(word vol, const char *parentRel, const char *geosName,
                Boolean native, const char *self, char *host)
{
    MemHandle mh;
    char name[NFS_LONGNAME + 1];
    word len = strlen(geosName), err;
    Boolean dosNames = (nfsVolumes[vol].NV_flags & NFS_NAMES_DOS) != 0;
    Boolean generate;

    if (len == 0 || len > NFS_LONGNAME || strchr(geosName, '\\')) {
        return ERROR_INVALID_LONGNAME;
    }
    strcpy(name, geosName);
    if (dosNames) {
        NfsSetCase(vol, name);
    }
    NfsEncodeName(vol, name, host);
    if (NfsSameHost(host, DIRNAME_FILE)) {
        return ERROR_INVALID_LONGNAME;
    }
    generate = FALSE;
    if (dosNames) {
        if (native && !NfsIsShortName(geosName)) {
            return ERROR_INVALID_LONGNAME;      /* as on DOS drives */
        }
        /* "%XX" is too long for 8.3, but a native file has no header for
         * its name */
        generate = !native && (!NfsIsShortName(geosName) ||
                               strchr(host, '%') != NULL);
    }
    if ((err = NfsListingFind(vol, parentRel, &mh)) != 0) {
        return err;
    }
    if (NfsNameTaken(mh, geosName, host, self)) {
        err = ERROR_FILE_EXISTS;
    } else if (generate) {
        err = NfsGenerateDosName(vol, mh, geosName, self, host);
    }
    NfsListingRelease(mh);
    return err;
}

/* Long and DOS name of an entry whose header (if any) is read */
static void
NfsAssignNames(NfsEntry *e, const byte *header)
{
    char natural[NFS_LONGNAME * 2 + 1];
    const char *host = NFS_ENTRY_NAME(e);
    Boolean lossy = FALSE;

    natural[0] = 0;
    if (header) {
        memcpy(natural, header + 4, NFS_LONGNAME);
        natural[NFS_LONGNAME] = 0;
    }
    if (!natural[0]) {
        lossy = NfsDecodeName(host, natural, sizeof(natural));
    }
    if (strlen(natural) > NFS_LONGNAME || lossy) {
        NfsShortenName(natural, host, e->NE_longName);
    } else {
        strcpy(e->NE_longName, natural);
    }
    /* ATTENTION: known limitation: no check for two entries with the
     * same long or DOS name (two GEOS files with one long name, or a
     * server name equal to the long name of a GEOS file). Both are
     * shown, a lookup finds the first of the best matches (see
     * NfsFindEntry). The upgrade path is a ~hash name for the later
     * one. */
    NfsDosNameOf(host, e->NE_dosName);
}

/***********************************************************************
 *      Dates
 ***********************************************************************/
#pragma code_seg("nfslist_TEXT")

/* Server time (seconds since 1970, UTC) as FileDate and FileTime.
 * ATTENTION: shown as UTC; GEOS has no time zone setting to convert. */
void
NfsDateTime(int64_t secs, word *date, word *time)
{
    dword s, days, y, m, d, era, doe, yoe, doy, mp;

    if (secs < 315532800L) {        /* before 1980 */
        *date = (0 << 9) | (1 << 5) | 1;
        *time = 0;
        return;
    }
    s = (dword)secs;
    days = s / 86400UL;
    s %= 86400UL;
    *time = (word)(((s / 3600) << 11) | (((s / 60) % 60) << 5) |
                   ((s % 60) / 2));

    /* Civil date from days since 1970 (H. Hinnant) */
    days += 719468UL;
    era = days / 146097UL;
    doe = days - era * 146097UL;
    yoe = (doe - doe / 1460 + doe / 36524 - doe / 146096) / 365;
    y = yoe + era * 400;
    doy = doe - (365 * yoe + yoe / 4 - yoe / 100);
    mp = (5 * doy + 2) / 153;
    d = doy - (153 * mp + 2) / 5 + 1;
    m = mp < 10 ? mp + 3 : mp - 9;
    if (m <= 2) {
        y++;
    }
    if (y > 1980 + 127) {
        y = 1980 + 127;
    }
    *date = (word)(((y - 1980) << 9) | (m << 5) | d);
}

/***********************************************************************
 *      Listings
 ***********************************************************************/
/* Next entry of listing mh: e = NULL for the first one. *mh is the
 * block of the entry returned, locked; at the end NULL, and no block is
 * locked. A caller that stops early unlocks *mh. */
NfsEntry *
NfsListingNext(MemHandle *mh, NfsEntry *e)
{
    NfsListingHeader *lh;
    MemHandle next;

    if (e == NULL) {
        lh = MemLock(*mh);
        e = (NfsEntry *)(lh + 1);
    } else {
        lh = MemDeref(*mh);
        e = NFS_ENTRY_NEXT(e);
    }
    while ((byte *)e >= (byte *)lh + lh->NLH_used) {
        next = lh->NLH_next;
        MemUnlock(*mh);
        if (next == NullHandle) {
            return NULL;
        }
        *mh = next;
        lh = MemLock(next);
        e = (NfsEntry *)(lh + 1);
    }
    return e;
}

static void
NfsListingFree(MemHandle mh)
{
    MemHandle next;

    while (mh) {
        next = ((NfsListingHeader *)MemLock(mh))->NLH_next;
        MemUnlock(mh);
        MemFree(mh);
        mh = next;
    }
}

/* A new listing block, locked; NullHandle if no memory */
static MemHandle
NfsListingBlock(void)
{
    MemHandle mh = MemAlloc(NFS_LISTING_BLOCK, HF_SWAPABLE,
                            HAF_ZERO_INIT | HAF_LOCK);

    if (mh) {
        ((NfsListingHeader *)MemDeref(mh))->NLH_used =
            sizeof(NfsListingHeader);
    }
    return mh;
}

/* Unlock the last block of a new listing and cut it to its size */
static void
NfsListingClose(MemHandle mh)
{
    word used = ((NfsListingHeader *)MemDeref(mh))->NLH_used;

    MemUnlock(mh);
    MemReAlloc(mh, used, 0);
}

/* Read the GEOS header of a file into nfsD->DS_header. Returns the bytes
 * read (0 if the file has no header or can't be read). */
static word
NfsReadHeader(struct unfs4_context *u, const char *rel, word want)
{
    uint8_t fh[4 + UNFS4_MAX_FH];
    int32_t n;

    if (unfs4_open_fh(u, rel, 0, fh)) {
        return 0;
    }
    n = unfs4_pread(u, fh, nfsD->DS_header, want, 0);
    if (n < NFS_HEADER_SIZE ||
        nfsD->DS_header[0] != ('G' | 0x80) || nfsD->DS_header[1] != 'E' ||
        nfsD->DS_header[2] != ('A' | 0x80) || nfsD->DS_header[3] != 'S') {
        return 0;
    }
    return (word)n;
}

/* Header data of an entry: from the old listing if the file is the
 * same (name, size, time), else from the server. */
static void
NfsFillHeader(word vol, const char *dirRel, NfsEntry *e, MemHandle old)
{
    struct unfs4_context *u = nfsVolumes[vol].NV_unfs4;
    NfsEntry *o;
    word got;
    dword rawSize = e->NE_size;

    if (old) {
        for (o = NfsListingNext(&old, NULL); o; o = NfsListingNext(&old, o)) {
            if (o->NE_id == e->NE_id && o->NE_date == e->NE_date &&
                o->NE_time == e->NE_time && o->NE_attrs == e->NE_attrs &&
                o->NE_size + (o->NE_hasHeader && !(o->NE_attrs & FA_SUBDIR) ?
                              NFS_HEADER_SIZE : 0) == rawSize &&
                strcmp(NFS_ENTRY_NAME(o), NFS_ENTRY_NAME(e)) == 0) {
                memcpy(e, o, sizeof(NfsEntry));
                MemUnlock(old);
                return;
            }
        }
    }

    got = 0;
    if (NfsJoin(nfsD->DS_rel, dirRel, NFS_ENTRY_NAME(e)) == 0) {
        if (e->NE_attrs & FA_SUBDIR) {
            if (strlen(nfsD->DS_rel) + 1 + sizeof(DIRNAME_FILE) <=
                sizeof(nfsD->DS_rel)) {
                strcat(nfsD->DS_rel, "/");
                strcat(nfsD->DS_rel, NfsDirFile(vol));
                got = NfsReadHeader(u, nfsD->DS_rel, NFS_HEADER_SIZE);
            }
        } else if (rawSize >= NFS_HEADER_SIZE) {
            got = NfsReadHeader(u, nfsD->DS_rel, NFS_HEADER_SIZE + 2);
        }
    }
    if (got) {
        e->NE_hasHeader = TRUE;
        memcpy(e->NE_kept, nfsD->DS_header + NFS_KEPT_START, NFS_KEPT_SIZE);
        memcpy(e->NE_created, nfsD->DS_header + NFS_GFH_CREATED, 4);
        memcpy(e->NE_desktop, nfsD->DS_header + NFS_GFH_DESKTOP, 16);
        if (!(e->NE_attrs & FA_SUBDIR)) {
            e->NE_size = rawSize - NFS_HEADER_SIZE;
            /* ExecutableFileHeader.EFH_attributes: first data word */
            if (NfsGet16(nfsD->DS_header + NFS_GFH_TYPE) == GFT_EXECUTABLE &&
                got >= NFS_HEADER_SIZE + 2) {
                e->NE_geodeAttrs = NfsGet16(nfsD->DS_header + NFS_HEADER_SIZE);
            }
        }
    }
    NfsAssignNames(e, got ? nfsD->DS_header : NULL);
}

/* Read a directory into a new listing */
static word
NfsBuildListing(word vol, const char *rel, MemHandle old, MemHandle *mhOut)
{
    struct unfs4_context *u = nfsVolumes[vol].NV_unfs4;
    struct unfs4_dir *dir;
    struct unfs4_dirent *de;
    NfsListingHeader *lh;
    NfsEntry *e;
    MemHandle first, mh, next;
    word need, len, err = 0;
    dword status;

    dir = unfs4_opendir(u, rel);
    if (dir == NULL) {
        return NfsError(ERROR_PATH_NOT_FOUND);
    }
    first = mh = NfsListingBlock();
    if (mh == NullHandle) {
        unfs4_closedir(u, dir);
        return ERROR_INSUFFICIENT_MEMORY;
    }
    lh = MemDeref(mh);

    /* Pass 1: names and attributes from READDIR */
    while ((de = unfs4_readdir(u, dir)) != NULL) {
        len = strlen(de->name);
        if (len == 0 || len > 255 || de->name[0] == '.' ||
            LocalCmpStringsNoCase(de->name, DIRNAME_FILE, 0) == 0 ||
            NfsIsHidden(vol, de->name) ||
            (de->attr.type != NF4REG && de->attr.type != NF4DIR) ||
            NfsJoin(nfsD->DS_rel, rel, de->name)) {
            continue;
        }
        need = sizeof(NfsEntry) + len + 1;
        if (lh->NLH_used + need > NFS_LISTING_BLOCK) {
            if ((next = NfsListingBlock()) == NullHandle) {
                err = ERROR_INSUFFICIENT_MEMORY;
                break;
            }
            lh->NLH_next = next;
            NfsListingClose(mh);
            mh = next;
            lh = MemDeref(mh);
        }
        e = (NfsEntry *)((byte *)lh + lh->NLH_used);
        e->NE_id = NfsIdFor(vol, nfsD->DS_rel);
        NfsDateTime(de->attr.mtime, &e->NE_date, &e->NE_time);
        if (de->attr.type == NF4DIR) {
            e->NE_attrs = FA_SUBDIR;
        } else {
            e->NE_size = de->attr.size >= 0x100000000LL ? 0xffffffffUL :
                         (dword)de->attr.size;
            /* ATTENTION: the owner's write bit, which is what GEOS may do
             * only if the export maps all clients to the owner
             * (all_squash,anonuid=...) */
            if (!(de->attr.mode & 0200)) {
                e->NE_attrs = FA_RDONLY;
            }
        }
        e->NE_hostLen = (byte)len;
        strcpy(NFS_ENTRY_NAME(e), de->name);
        lh->NLH_used += need;
        lh->NLH_count++;
    }
    NfsListingClose(mh);
    status = u->status;
    unfs4_closedir(u, dir);
    /* Not only a lost connection: a directory the server doesn't let us
     * read must not look empty, a copy would lose its files silently */
    if (status) {
        err = NfsError(ERROR_PATH_NOT_FOUND);   /* may free u */
    }

    /* Pass 2: GEOS headers and names */
    mh = first;
    for (e = err ? NULL : NfsListingNext(&mh, NULL); e;
         e = NfsListingNext(&mh, e)) {
        NfsFillHeader(vol, rel, e, old);
        if (u->status == UNFS4_ERR_CONN) {
            MemUnlock(mh);
            err = NfsError(ERROR_PATH_NOT_FOUND);
            break;
        }
    }
    if (err) {
        NfsListingFree(first);
        return err;
    }
    *mhOut = first;
    return 0;
}

/* Listing of a directory; NfsListingRelease when done. */
word
NfsListingFind(word vol, const char *rel, MemHandle *mh)
{
    dword id = NfsIdFor(vol, rel), now = TimerGetCount();
    NfsListingSlot *s, *same = NULL, *slot = NULL;
    MemHandle newBlock;
    word i, err;

    for (i = 0; i < NFS_LISTINGS; i++) {
        s = &nfsD->DS_listings[i];
        if (s->NLS_block && s->NLS_vol == vol && s->NLS_dirId == id &&
            (!same || s->NLS_built > same->NLS_built)) {
            same = s;
        }
    }
    if (same && now - same->NLS_built < NFS_LISTING_AGE) {
        same->NLS_refs++;
        *mh = same->NLS_block;
        return 0;
    }

    /* A slot for the new listing: the old one of this directory if
     * nobody uses it, else a free or the oldest unused one. */
    if (same && same->NLS_refs == 0) {
        slot = same;
    } else {
        for (i = 0; i < NFS_LISTINGS; i++) {
            s = &nfsD->DS_listings[i];
            if (s->NLS_refs == 0 &&
                (!slot || !s->NLS_block ||
                 (slot->NLS_block && s->NLS_built < slot->NLS_built))) {
                slot = s;
            }
        }
    }
    if (!slot) {
        return ERROR_TOO_MANY_OPEN_FILES;
    }
    err = NfsBuildListing(vol, rel, same ? same->NLS_block : NullHandle,
                          &newBlock);
    if (err) {
        return err;
    }
    if (slot->NLS_block) {
        NfsListingFree(slot->NLS_block);
    }
    slot->NLS_block = newBlock;
    slot->NLS_vol = vol;
    slot->NLS_dirId = id;
    slot->NLS_built = TimerGetCount();
    slot->NLS_refs = 1;
    *mh = newBlock;
    return 0;
}

/*
 * May we list directory rel? Returns 0, or the error.
 * ATTENTION: FileEnum in the kernel loses the errors of a file system
 * driver (a "test" clears the carry at its label "done"), so a directory
 * the server doesn't let us read looks empty there. The check is made when
 * GEOS enters the directory instead, where errors are reported.
 */
word
NfsCheckDir(word vol, const char *rel)
{
    struct unfs4_context *u = nfsVolumes[vol].NV_unfs4;
    struct unfs4_dir *dir;
    NfsListingSlot *s;
    dword id = NfsIdFor(vol, rel), now = TimerGetCount();
    dword status;
    word i;

    for (i = 0; i < NFS_LISTINGS; i++) {
        s = &nfsD->DS_listings[i];
        if (s->NLS_block && s->NLS_vol == vol && s->NLS_dirId == id &&
            now - s->NLS_built < NFS_LISTING_AGE) {
            return 0;               /* we have just read it */
        }
    }
    dir = unfs4_opendir(u, rel);
    if (dir == NULL) {
        return NfsError(ERROR_PATH_NOT_FOUND);
    }
    unfs4_readdir(u, dir);
    status = u->status;
    unfs4_closedir(u, dir);
    return status ? NfsError(ERROR_PATH_NOT_FOUND) : 0;
}

/*
 * We changed directory dirId (itemId changed, 0 = an entry came or
 * went): its listings are read again on the next use, and the header
 * of itemId is not taken over from the old listing (its size and time
 * may not have changed in the 2 seconds DOS times resolve).
 */
void
NfsListingInvalidate(word vol, dword dirId, dword itemId)
{
    NfsListingSlot *s;
    NfsEntry *e;
    NfsWatch *w;
    MemHandle cur;
    word i;

    for (i = 0; i < NFS_WATCHES; i++) {
        w = &nfsD->DS_watches[i];
        if (w->NW_dirId == dirId && w->NW_vol == vol) {
            w->NW_resync = TRUE;
        }
    }
    for (i = 0; i < NFS_LISTINGS; i++) {
        s = &nfsD->DS_listings[i];
        if (!s->NLS_block || s->NLS_vol != vol || s->NLS_dirId != dirId) {
            continue;
        }
        s->NLS_built -= NFS_LISTING_AGE;    /* too old now */
        cur = s->NLS_block;
        for (e = itemId ? NfsListingNext(&cur, NULL) : NULL; e;
             e = NfsListingNext(&cur, e)) {
            if (e->NE_id == itemId) {
                e->NE_id = 0;
            }
        }
    }
}

/***********************************************************************
 *      Changes made on the server
 ***********************************************************************/
#pragma code_seg("nfswatch_TEXT")

static void
NfsWatchFree(NfsWatch *w)
{
    if (w->NW_seen) {
        MemFree(w->NW_seen);
    }
    NfsStrFree(w->NW_rel);
    w->NW_seen = NullHandle;
    w->NW_rel = 0;
    w->NW_dirId = 0;
}

/* Remember the entries of a listing as what a watch saw */
static void
NfsWatchTake(NfsWatch *w, MemHandle listing)
{
    NfsEntry *e;
    NfsSeen *seen;
    word n = 0;
    MemHandle mh;

    mh = MemAlloc(NFS_SEEN_MAX * sizeof(NfsSeen), HF_SWAPABLE, HAF_LOCK);
    if (mh) {
        seen = MemDeref(mh);
        for (e = NfsListingNext(&listing, NULL); e;
             e = NfsListingNext(&listing, e)) {
            if (n == NFS_SEEN_MAX) {
                MemUnlock(listing);
                break;
            }
            seen[n].NS_id = e->NE_id;
            seen[n].NS_size = e->NE_size;
            seen[n].NS_date = e->NE_date;
            seen[n].NS_time = e->NE_time;
            seen[n].NS_attrs = e->NE_attrs;
            n++;
        }
        MemUnlock(mh);
        MemReAlloc(mh, n ? n * sizeof(NfsSeen) : 1, 0);
    }
    /* ATTENTION: no memory: everything shows as new */
    if (w->NW_seen) {
        MemFree(w->NW_seen);
    }
    w->NW_seen = mh;
    w->NW_count = n;
    w->NW_resync = FALSE;
}

/* GEOS enumerates a directory: watch it */
void
NfsWatchDir(word vol, const char *rel, MemHandle listing)
{
    dword id = NfsIdFor(vol, rel);
    NfsWatch *w, *slot = NULL;
    word i;

    for (i = 0; i < NFS_WATCHES; i++) {
        w = &nfsD->DS_watches[i];
        if (w->NW_dirId == id && w->NW_vol == vol) {
            w->NW_used = ++nfsClock;
            if (w->NW_resync) {
                NfsWatchTake(w, listing);
            }
            return;
        }
        if (!slot || !w->NW_dirId ||
            (slot->NW_dirId && w->NW_used < slot->NW_used)) {
            slot = w;
        }
    }
    NfsWatchFree(slot);
    slot->NW_vol = vol;
    slot->NW_dirId = id;
    slot->NW_used = ++nfsClock;
    slot->NW_rel = NfsStrSet(0, rel);
    NfsWatchTake(slot, listing);
}

static void
NfsQueueChange(word vol, word type, dword id, const char *name)
{
    NfsChange *c;

    if (nfsChangeCount == NFS_CHANGES) {
        return;
    }
    c = &nfsD->DS_changes[(nfsChangeHead + nfsChangeCount++) % NFS_CHANGES];
    c->NC_vol = vol;
    c->NC_type = type;
    c->NC_id = id;
    strcpy(c->NC_name, name ? name : "");
}

/* Compare a watch with a new listing of its directory. Clears NS_id
 * of the entries it finds: what NfsWatchTake then replaces. */
static void
NfsWatchCompare(NfsWatch *w, MemHandle listing)
{
    NfsEntry *e;
    NfsSeen *seen = w->NW_seen ? MemLock(w->NW_seen) : NULL;
    word i = 0, j;

    /* New and changed entries */
    for (e = NfsListingNext(&listing, NULL); e;
         e = NfsListingNext(&listing, e)) {
        if (i++ == NFS_SEEN_MAX) {
            MemUnlock(listing);
            break;
        }
        for (j = 0; j < w->NW_count && seen[j].NS_id != e->NE_id; j++) {
        }
        if (j == w->NW_count) {
            NfsQueueChange(w->NW_vol, NFS_CHANGE_CREATE, w->NW_dirId,
                           e->NE_longName);
            continue;
        }
        seen[j].NS_id = 0;
        if (!(e->NE_attrs & FA_SUBDIR) &&
            (seen[j].NS_size != e->NE_size ||
             seen[j].NS_date != e->NE_date ||
             seen[j].NS_time != e->NE_time)) {
            NfsQueueChange(w->NW_vol, NFS_CHANGE_CONTENTS, e->NE_id, NULL);
        } else if (seen[j].NS_attrs != e->NE_attrs) {
            NfsQueueChange(w->NW_vol, NFS_CHANGE_ATTRIBUTES, e->NE_id, NULL);
        }
    }
    /* Deleted entries: those not found */
    for (j = 0; j < w->NW_count; j++) {
        if (seen[j].NS_id) {
            NfsQueueChange(w->NW_vol, NFS_CHANGE_DELETE, seen[j].NS_id, NULL);
        }
    }
    if (seen) {
        MemUnlock(w->NW_seen);
    }
}

/*
 * Read the watched directories of a volume again and queue what changed
 * since the last time (not what GEOS changed itself: see NW_resync).
 * Returns 0, or the error that stopped the poll.
 */
word
NfsPollChanges(word vol)
{
    NfsWatch *w;
    MemHandle mh;
    char rel[NFS_MAX_REL + 1];
    word i, err;

    for (i = 0; i < NFS_WATCHES; i++) {
        w = &nfsD->DS_watches[i];
        if (!w->NW_dirId || w->NW_vol != vol) {
            continue;
        }
        NfsStrGet(w->NW_rel, rel);
        err = NfsListingFind(vol, rel, &mh);
        if (err == ERROR_FILE_NOT_FOUND || err == ERROR_PATH_NOT_FOUND ||
            err == ERROR_ACCESS_DENIED) {
            /* Gone: the parent's watch reports it. Or not readable any
             * more: the other watches must go on. */
            NfsWatchFree(w);
            continue;
        }
        if (err) {
            return err;
        }
        if (!w->NW_resync) {
            NfsWatchCompare(w, mh);
        }
        NfsWatchTake(w, mh);
        NfsListingRelease(mh);
    }
    return 0;
}

/* Next queued change of a volume; FALSE if there is none */
Boolean
NfsNextChange(word vol, NfsChange *out)
{
    NfsChange *c;

    while (nfsChangeCount) {
        c = &nfsD->DS_changes[nfsChangeHead];
        nfsChangeHead = (nfsChangeHead + 1) % NFS_CHANGES;
        nfsChangeCount--;
        if (c->NC_vol == vol) {
            *out = *c;
            return TRUE;
        }
        /* ATTENTION: changes of other volumes are dropped; the driver
         * polls volume by volume, so there are none */
    }
    return FALSE;
}

/* A directory was renamed, moved or removed: forget the IDs of it and
 * of the directories below it (their paths, and so their IDs, change) */
void
NfsForgetDirs(word vol, const char *rel)
{
    NfsWatch *w = nfsD->DS_watches;
    NfsDir *d = nfsD->DS_dirs;
    word i, len = strlen(rel);

    for (i = 0; i < NFS_WATCHES; i++) {
        if (w[i].NW_dirId && w[i].NW_vol == vol &&
            NfsStrIsBelow(w[i].NW_rel, rel, len)) {
            NfsWatchFree(&w[i]);
        }
    }
    for (i = 0; i < NFS_DIRS; i++) {
        if (d[i].ND_used && d[i].ND_vol == vol &&
            NfsStrIsBelow(d[i].ND_rel, rel, len)) {
            NfsStrFree(d[i].ND_rel);
            d[i].ND_rel = 0;
            d[i].ND_used = 0;
        }
    }
}

#pragma code_seg("nfslist_TEXT")

void
NfsListingRelease(MemHandle mh)
{
    NfsListingSlot *s = nfsD->DS_listings;
    word i;

    for (i = 0; i < NFS_LISTINGS; i++) {
        if (s[i].NLS_block == mh && s[i].NLS_refs) {
            s[i].NLS_refs--;
            return;
        }
    }
}

/* Find an entry by GEOS name, server name or DOS name (byHost: server
 * name only; aliases FALSE: no DOS names). Copies it to lk->NL_entry
 * and lk->NL_host. The server's names are case-sensitive: "a.txt" and
 * "A.TXT" may both be there, so the best match counts, not the first:
 * GEOS name, server name, GEOS name ignoring case, DOS name. */
static Boolean
NfsFindEntry(MemHandle mh, const char *name, Boolean byHost, Boolean aliases,
             NfsLookup *lk)
{
    NfsEntry *e;
    char dos[NFS_DOSNAME];
    Boolean isDos = !byHost && aliases && NfsToDosName(name, dos);
    word rank, best = 0;            /* 4 = best match, 0 = none */

    for (e = NfsListingNext(&mh, NULL); e; e = NfsListingNext(&mh, e)) {
        if (!byHost && strcmp(e->NE_longName, name) == 0) {
            rank = 4;
        } else if (strcmp(NFS_ENTRY_NAME(e), name) == 0) {
            rank = byHost ? 4 : 3;
        } else if (byHost) {
            continue;
        } else if (LocalCmpStringsNoCase(e->NE_longName, name, 0) == 0) {
            rank = 2;
        } else if (isDos && memcmp(e->NE_dosName, dos, NFS_DOSNAME) == 0) {
            rank = 1;
        } else {
            continue;
        }
        if (rank > best) {
            best = rank;
            memcpy(&lk->NL_entry, e, sizeof(NfsEntry));
            strcpy(lk->NL_host, NFS_ENTRY_NAME(e));
            if (best == 4) {
                MemUnlock(mh);
                break;
            }
        }
    }
    return best != 0;
}

/* The entry of a directory itself (rel = its path) */
static word
NfsDirEntry(word vol, const char *rel, NfsLookup *lk)
{
    const char *slash = strrchr(rel, '/');
    const char *name = slash ? slash + 1 : rel;
    char parent[NFS_MAX_REL + 1];
    MemHandle mh;
    word err;

    if (!*rel) {
        /* The root: named after the last part of the export */
        memset(&lk->NL_entry, 0, sizeof(NfsEntry));
        lk->NL_entry.NE_id = NFS_ROOT_ID(vol);
        lk->NL_entry.NE_attrs = FA_SUBDIR;
        lk->NL_entry.NE_date = (0 << 9) | (1 << 5) | 1;
        NfsStrGet(nfsVolumes[vol].NV_export, parent);
        name = strrchr(parent, '/');
        name = (name && name[1]) ? name + 1 : "NFS";
        strncpy(lk->NL_entry.NE_longName, name, NFS_LONGNAME);
        memset(lk->NL_entry.NE_dosName, ' ', NFS_DOSNAME);
        lk->NL_host[0] = 0;
        return 0;
    }
    memcpy(parent, rel, name - rel);
    parent[slash ? name - rel - 1 : 0] = 0;
    err = NfsListingFind(vol, parent, &mh);
    if (err) {
        return err;
    }
    if (!NfsFindEntry(mh, name, TRUE, FALSE, lk)) {
        err = ERROR_PATH_NOT_FOUND;
    }
    NfsListingRelease(mh);
    return err;
}

/***********************************************************************
 *      Path lookup
 ***********************************************************************/
/*
 * Resolve a GEOS path: components separated by '\', absolute if it
 * starts with '\', else relative to directory baseId. lk->NL_exists
 * tells whether the final component exists; the error is for problems
 * on the way there. With finalAlias FALSE the final component must be
 * a real name, not a DOS name (when creating: a new name may be the DOS
 * name of another file). lk->NL_last is the final component as given.
 */
word
NfsLookupPath(word vol, dword baseId, const char *path, Boolean finalAlias,
              NfsLookup *lk)
{
    char *comps[32];
    char *p, *slash;
    word n = 0, i, err;
    MemHandle mh;
    Boolean found;

    lk->NL_exists = FALSE;
    lk->NL_last[0] = 0;
    if (strlen(path) >= NFS_MAX_PATH) {
        return ERROR_PATH_TOO_LONG;
    }
    strcpy(nfsD->DS_path, path);
    p = nfsD->DS_path;
    if (*p == '\\') {
        lk->NL_rel[0] = 0;
        p++;
    } else if ((err = NfsDirRel(vol, baseId, lk->NL_rel)) != 0) {
        return err;
    }

    /* Split into components; "." and ".." are resolved here */
    while (*p) {
        char *c = p;

        while (*p && *p != '\\') {
            p++;
        }
        if (*p) {
            *p++ = 0;
        }
        if (!*c || strcmp(c, ".") == 0) {
            continue;
        }
        if (strcmp(c, "..") == 0) {
            if (n) {
                n--;
            } else {
                slash = strrchr(lk->NL_rel, '/');
                *(slash ? slash : lk->NL_rel) = 0;
            }
            continue;
        }
        if (n == sizeof(comps) / sizeof(comps[0])) {
            return ERROR_PATH_TOO_LONG;
        }
        comps[n++] = c;
    }

    if (n == 0) {
        /* The base directory itself */
        strcpy(lk->NL_parentRel, lk->NL_rel);
        lk->NL_parentId = NfsIdFor(vol, lk->NL_rel);
        err = NfsDirEntry(vol, lk->NL_rel, lk);
        lk->NL_exists = (err == 0);
        return err;
    }

    for (i = 0; i < n; i++) {
        err = NfsListingFind(vol, lk->NL_rel, &mh);
        if (err) {
            return err == ERROR_FILE_NOT_FOUND ? ERROR_PATH_NOT_FOUND : err;
        }
        found = NfsFindEntry(mh, comps[i], FALSE, i + 1 < n || finalAlias, lk);
        NfsListingRelease(mh);
        if (i + 1 == n) {
            strcpy(lk->NL_last, comps[i]);
            strcpy(lk->NL_parentRel, lk->NL_rel);
            lk->NL_parentId = NfsIdFor(vol, lk->NL_rel);
            NfsRememberDir(vol, lk->NL_parentId, lk->NL_parentRel);
            if (found) {
                if (NfsJoin(lk->NL_rel, lk->NL_parentRel, lk->NL_host)) {
                    return ERROR_PATH_TOO_LONG;
                }
                lk->NL_exists = TRUE;
            }
            return 0;
        }
        if (!found || !(lk->NL_entry.NE_attrs & FA_SUBDIR)) {
            return ERROR_PATH_NOT_FOUND;
        }
        if (NfsJoin(lk->NL_rel, lk->NL_rel, lk->NL_host)) {
            return ERROR_PATH_TOO_LONG;
        }
    }
    return ERROR_PATH_NOT_FOUND;    /* not reached */
}

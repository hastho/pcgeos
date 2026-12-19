/***********************************************************************
 *
 * PROJECT:      PC GEOS
 * MODULE:       NfsLib
 * FILE:         nfslib.h
 *
 * AUTHOR:       OpenCode/Thomas Hass, Dec 2026
 *
 * DESCRIPTION:
 *      Shared definitions of the NFS library, the backend of the NFS
 *      file system driver (Driver/IFS/NfsFS).
 *
 *      The driver hands each request over as a NfsFrame. Its layout
 *      and the function numbers must match NfsFsFrame and
 *      NfsFsFunction in Driver/IFS/NfsFS/nfsfsConstant.def, which are
 *      the HostFsFrame of the host file system driver.
 *
 *      Names and IDs follow the semantics of the host file system
 *      (pcgeos-basebox, src/geos/hostfs_volume.h), re-implemented:
 *        - A file that starts with a GEOS file header is a GEOS file:
 *          its GEOS name and extended attributes come from the header,
 *          its data starts after it.
 *        - @DIRNAME.000 supplies a directory's GEOS name and
 *          attributes and is never listed.
 *        - Other names are the server name, with "%XX" decoded to
 *          GEOS character XX. Names starting with '.' are hidden.
 *        - Names longer than 32 characters, or with characters GEOS
 *          can't show, are cut and get "~" plus a hash of the server
 *          name. Valid 8.3 names are their own DOS name, all others
 *          get "X~HHHHHH.EXT".
 *        - IDs are FNV-1a hashes of the path from the export root.
 *
 ***********************************************************************/
#ifndef _NFSLIB_H_
#define _NFSLIB_H_

#include <geos.h>
#include <file.h>
#include <stdint.h>
#include "ps2iop-compat.h"
#include "unfs4.h"

/* Must match NFSFS_MAX_DRIVES (nfsfsConstant.def) */
#define NFS_MAX_VOLUMES     8

/* Root directory ID of volume v: NFS_ROOT_ID_HIGH:v (NFSFS_ROOT_ID_HIGH) */
#define NFS_ROOT_ID_HIGH    0x4e46
#define NFS_ROOT_ID(v)      (((dword)NFS_ROOT_ID_HIGH << 16) | (v))

#define NFS_HEADER_SIZE     256     /* GeosFileHeader */
#define NFS_LONGNAME        32      /* FILE_LONGNAME_LENGTH */
#define NFS_DOSNAME         11      /* 8.3 name, space-padded, no dot */
#define NFS_MAX_REL         200     /* path from the export root */
#define NFS_MAX_PATH        256     /* GEOS path of a request */
#define NFS_MAX_HOST        (3 * NFS_LONGNAME + 1)  /* new server name */

/*
 * Request frame (NfsFsFrame)
 */
typedef enum {
    NFF_CUR_PATH_SET = 1,
    NFF_OPEN,
    NFF_CREATE,
    NFF_CREATE_DIR,
    NFF_DELETE_DIR,
    NFF_DELETE_FILE,
    NFF_RENAME,
    NFF_MOVE,
    NFF_GET_ATTRS,
    NFF_SET_ATTRS,
    NFF_PATH_GET_EXT,
    NFF_PATH_SET_EXT,
    NFF_PATH_GET_ALL_SIZE,
    NFF_PATH_GET_ALL_FILL,

    NFF_READ = 32,
    NFF_WRITE,
    NFF_POSITION,
    NFF_TRUNCATE,
    NFF_COMMIT,
    NFF_GET_DATE_TIME,
    NFF_SET_DATE_TIME,
    NFF_FILE_SIZE,
    NFF_ADD_REFERENCE,
    NFF_CHECK_DIRTY,
    NFF_CLOSE,
    NFF_GET_FILE_ID,
    NFF_CHECK_NATIVE,
    NFF_HANDLE_GET_EXT,
    NFF_HANDLE_SET_EXT,
    NFF_HANDLE_GET_ALL_SIZE,
    NFF_HANDLE_GET_ALL_FILL,

    NFF_ENUM_BEGIN = 64,
    NFF_ENUM_NEXT,
    NFF_ENUM_END,

    NFF_DISK_INFO = 80,
    NFF_POLL_CHANGES
} NfsFunction;

#define NFS_NOTIFY_NAME     36      /* FILE_LONGNAME_BUFFER_SIZE */

typedef struct {
    word    NF_func;
    word    NF_result;              /* FileError, 0 if successful */
    word    NF_ax;
    word    NF_bx;
    word    NF_cx;
    word    NF_dx;
    word    NF_si;
    word    NF_di;
    word    NF_ds;
    word    NF_es;
    dword   NF_dirId;               /* base of relative paths, 0 = root */
    word    NF_handle;              /* our file handle (handle ops) */
    word    NF_disk;                /* for FEA_DISK */
    word    NF_pathInfo;            /* for FEA_PATH_INFO */
    word    NF_driveStatus;         /* for FEA_DRIVE_STATUS */
    dword   NF_aux;
    dword   NF_auxId;
    word    NF_notifyType;          /* FileChangeNotificationType+1 */
    dword   NF_notifyId;
    char    NF_notifyName[NFS_NOTIFY_NAME];
    word    NF_notify2Type;
    dword   NF_notify2Id;
    word    NF_volume;
} NfsFrame;

/* Far pointer from a segment and offset in the frame */
#define NFS_PTR(seg, off)   ((void *)(((dword)(seg) << 16) | (word)(off)))

/*
 * One directory entry, as GEOS sees it. In a listing, the server name
 * follows each entry (NE_hostLen chars and a null).
 */
#define NFS_GFH_TYPE        40      /* GeosFileHeader offsets */
#define NFS_GFH_FLAGS       42
#define NFS_GFH_RELEASE     44
#define NFS_GFH_PROTOCOL    52
#define NFS_GFH_TOKEN       56
#define NFS_GFH_CREATOR     62
#define NFS_GFH_USER_NOTES  68
#define NFS_GFH_NOTICE      168
#define NFS_GFH_CREATED     200
#define NFS_GFH_PASSWORD    204
#define NFS_GFH_DESKTOP     212

/* Header bytes kept in an entry: type, flags, release, protocol, token,
 * creator (contiguous). The others are read again when asked for. */
#define NFS_KEPT_START      NFS_GFH_TYPE
#define NFS_KEPT_SIZE       (NFS_GFH_USER_NOTES - NFS_GFH_TYPE)

typedef struct {
    dword   NE_id;
    dword   NE_size;                /* data size (without header) */
    word    NE_date;                /* FileDate, modification */
    word    NE_time;                /* FileTime */
    byte    NE_attrs;               /* FileAttrs */
    byte    NE_hasHeader;           /* GEOS file, or dir with @DIRNAME.000 */
    word    NE_geodeAttrs;
    byte    NE_kept[NFS_KEPT_SIZE];
    byte    NE_created[4];
    byte    NE_desktop[16];
    char    NE_longName[NFS_LONGNAME + 1];
    char    NE_dosName[NFS_DOSNAME];
    byte    NE_hostLen;
} NfsEntry;

#define NFS_ENTRY_NAME(e)   ((char *)((e) + 1))
#define NFS_ENTRY_NEXT(e)   ((NfsEntry *)((byte *)((e) + 1) + (e)->NE_hostLen + 1))

/* A listing is a chain of movable blocks of at most NFS_LISTING_BLOCK
 * bytes: each has this header, then NLH_count entries. The first block
 * is the listing; it has no entries if the directory is empty. */
#define NFS_LISTING_BLOCK   6144

typedef struct {
    MemHandle NLH_next;             /* next block, 0 at the end */
    word    NLH_count;              /* entries in this block */
    word    NLH_used;               /* bytes, with this header */
} NfsListingHeader;

/*
 * A volume: one export of a server.
 */
/*
 * Name flags: GEOS.INI [nfsfs] "nameFlags <drive>" = sum of the values,
 * for one drive, or nameFlags for all drives. Without a key: 0, or
 * NFS_NAMES_DOS + NFS_NAMES_ANY_CASE if [os2] lfn = false.
 */
typedef WordFlags NfsNameFlags;
#define NFS_NAMES_DOS       1       /* new items get 8.3 names, as from the
                                     * DOS drivers: the GEOS name is in the
                                     * header or in @DIRNAME.000 */
#define NFS_NAMES_LOWER     2       /* with _DOS: lower case, not upper */
#define NFS_NAMES_ANY_CASE  4       /* with _DOS: show all items, not only
                                     * those in the case of new names */
#define NFS_NAMES_CODE_PAGE 8       /* new names in the DOS code page (for
                                     * mars_nwe), not in UTF-8 */

typedef struct {
    byte                    NV_valid;   /* the INI line was usable */
    NfsNameFlags            NV_flags;
    ChunkHandle             NV_name;    /* drive name (NfsStrGet) */
    dword                   NV_ip;      /* network byte order */
    ChunkHandle             NV_export;  /* path (NfsStrGet) */
    struct unfs4_context    *NV_unfs4;  /* NULL until connected; it
                                         * points into NV_unfs4Block,
                                         * so only during a request */
    MemHandle               NV_unfs4Block;  /* locked during a request */
    word                    NV_socket;  /* Socket, 0 if none */
    Boolean                 NV_noAnswer;    /* the last try to connect
                                             * ended by a timeout... */
    dword                   NV_noAnswerTime;    /* ...at this time */
} NfsVolume;

extern NfsVolume nfsVolumes[NFS_MAX_VOLUMES];
extern NfsVolume *nfsCurVol;

/* Result of resolving a GEOS path */
typedef struct {
    byte        NL_exists;              /* final component found */
    dword       NL_parentId;
    char        NL_parentRel[NFS_MAX_REL + 1];
    char        NL_rel[NFS_MAX_REL + 1];/* the item, if it exists */
    NfsEntry    NL_entry;               /* the item, if it exists */
    char        NL_host[256];           /* its server name */
    char        NL_last[NFS_MAX_PATH];  /* final component as given */
} NfsLookup;

/* nfslib.goc */
word NfsConnectVolume(word vol);
word NfsError(word dflt);

/* nfsdir.c */
word NfsDirBegin(void);
void NfsDirEnd(void);
ChunkHandle NfsStrSet(ChunkHandle ch, const char *s);
void NfsStrGet(ChunkHandle ch, char *buf);
void NfsStrFree(ChunkHandle ch);
dword NfsIdFor(word vol, const char *rel);
void NfsRememberDir(word vol, dword id, const char *rel);
word NfsDirRel(word vol, dword id, char *rel);
/* A change made on the server (NfsPollChanges) */
#define NFS_CHANGE_CREATE   0       /* FCNT_CREATE: NC_id = directory */
#define NFS_CHANGE_DELETE   3       /* FCNT_DELETE */
#define NFS_CHANGE_CONTENTS 4       /* FCNT_CONTENTS */
#define NFS_CHANGE_ATTRIBUTES 5     /* FCNT_ATTRIBUTES */

typedef struct {
    word    NC_vol;
    word    NC_type;                /* FileChangeNotificationType */
    dword   NC_id;
    char    NC_name[NFS_LONGNAME + 1];  /* NFS_CHANGE_CREATE */
} NfsChange;

void NfsWatchDir(word vol, const char *rel, MemHandle listing);
word NfsPollChanges(word vol);
Boolean NfsNextChange(word vol, NfsChange *out);
word NfsLookupPath(word vol, dword baseId, const char *path,
                   Boolean finalAlias, NfsLookup *lk);
word NfsListingFind(word vol, const char *rel, MemHandle *mh);
void NfsListingRelease(MemHandle mh);
word NfsCheckDir(word vol, const char *rel);
NfsEntry *NfsListingNext(MemHandle *mh, NfsEntry *e);
void NfsListingInvalidate(word vol, dword dirId, dword itemId);
void NfsForgetDirs(word vol, const char *rel);
void NfsDosNameOf(const char *host, char *out);
word NfsMakeHostName(word vol, const char *parentRel, const char *geosName,
                     Boolean native, const char *self, char *host);
const char *NfsDirFile(word vol);
void NfsDateTime(int64_t secs, word *date, word *time);
word NfsJoin(char *dst, const char *parent, const char *name);

#endif /* _NFSLIB_H_ */

/***********************************************************************
 *
 * PROJECT:      PC GEOS
 * FILE:         nfsIni.h
 *
 * AUTHOR:       OpenCode/Thomas Hass, Dec 2026
 *
 * DESCRIPTION:
 *      The GEOS.INI settings of the NFS file system driver, shared by
 *      the NFS library (Library/NFS4), which reads them, and the file
 *      manager tool that changes them (Library/FMTools/NetDrv).
 *
 *          [nfs]
 *          drives = {
 *          NAS=192.168.1.10:/srv/nfs/geos
 *          }
 *          nameFlags NAS = 5
 *
 *      The driver (Driver/IFS/NFS) reads the drive names at startup.
 *
 ***********************************************************************/
#ifndef _NFSINI_H_
#define _NFSINI_H_

#define NFS_CATEGORY        "nfs"
#define NFS_DRIVES_KEY      "drives"
#define NFS_FLAGS_KEY       "nameFlags"     /* all drives, or with a space
                                             * and the name for one drive */

/* Must match NFS_MAX_DRIVES (nfsConstant.def); more lines are ignored */
#define NFS_MAX_VOLUMES     8
#define NFS_MAX_DRIVE_NAME  31      /* more is cut, see nfsInit.asm */
#define NFS_MAX_REL         200     /* path, also that of the export */

/*
 * Name flags: the sum of these values. Without a key: 0, or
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

#endif /* _NFSINI_H_ */

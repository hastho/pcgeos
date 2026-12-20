# NFS file system driver: edge case journal

This journal lists each edge case of the NFS driver (`Driver/IFS/NFS`,
`Library/NFS4`) that we identified, and the result of its test.

Status values:

- **PASS**: tested, the result is correct.
- **FAIL**: tested, the result is wrong. The row names the cause if it is known.
- **LIMIT**: tested, the result is a known limitation.
- **CODE**: found in the source code, not tested yet.
- **OPEN**: not tested yet.

## Test setup

| Item | Value |
|---|---|
| Client | 86Box 6.0, Pentium 100, 32 MB, NE2000 with the Crynwr packet driver, FreeDOS, EC build |
| Network | 86Box NAT, DHCP |
| Server | Raspberry Pi 3, Debian 13, Linux knfsd 2.8.3, NFSv4.0 |
| Export options | `rw,sync,no_subtree_check,insecure,all_squash,anonuid=1000,anongid=1000` |
| Drive C: | FAT, long file names off (`[os2] lfn = false`, no host interface) |

The result is checked on the server (`cmp`, `stat`) or in the disk image, not
only on the screen.

## Names of new files: `nameFlags`

`GEOS.INI` sets how the driver names new files and folders on the server:

```
[nfs]
drives = {
NFS=192.168.1.10:/srv/nfs/dos
}
nameFlags = 0
nameFlags NFS = 5
```

`nameFlags <drive>` is for one drive, `nameFlags` is for all other drives. The
value is the sum of these flags:

| Value | Meaning |
|---|---|
| 1 | New names are upper-case 8.3 names, as on a DOS drive. The long name is in the GEOS header or in `@DIRNAME.000`. Files and folders with lower-case letters are hidden |
| 2 | With 1: lower case, not upper case |
| 4 | With 1: show all files and folders, and ignore the case |
| 8 | New names are in the DOS code page, not in UTF-8. Only for servers where mars_nwe uses the same files |

Without a key the value is 0 (native long names). If `[os2] lfn = false`, it is
5. The flags agree with the volume options of mars_nwe: 1 is no option, 3 is
`k`, 5 is `i`.

The driver finds the character set of each name on the server without a
setting: a name that is valid UTF-8 is UTF-8, all others are in the DOS code
page. Thus files from Samba, Linux and mars_nwe can be in the same folder.

## Connection

| ID | Case | Expected | Result | Status | Date |
|---|---|---|---|---|---|
| C1 | DHCP reply shorter than 300 bytes | Address accepted | The TCP/IP driver rejected it. Fixed in `305987942`, drive opens in about 3 s | PASS | 2026-12-19 |
| C2 | No DHCP server answers | Error after a short time | `LinkOpenLink` has no timeout, the 10 s `NFS_TIMEOUT` does not apply | CODE | 2026-12-19 |
| C3 | The server does not export to the network of the client | Error message | Found on a real PC: the window of the drive closed at once, without a message. `FolderSetPath` and `FolderScan` in the file manager dropped the error. Corrected: "Unable to locate this drive" (FM-04). GeoWrite was correct before. When the server allows the client, the drive opens without a restart of GEOS. Test: a tunnel to pi3, which the server sees as 127.0.0.1 | PASS | 2026-12-19 |
| C4 | The exported folder does not exist on the server | Error message | FM-04, as C3 | PASS | 2026-12-19 |
| C5 | The connection is lost while a window is open: open a folder, `Rescan` | Error message | FM-04. After `Rescan` the window of the folder closes. When the connection is there again, the windows work without a restart | PASS | 2026-12-19 |
| C6 | No computer has the IP address of the server | Error message after about 10 s | FM-04 after 11 s. The other drives work then. Before the correction, GEOS did not come back (more than 8 minutes): the TCP/IP driver did not use the timeout of the caller for the connection. Fixed in `90e49a1c9`. Then the message came after 42 s, because GEOS tries about 4 times. Now nfs4 does not try again for 15 s after a server did not answer. If the user selects OK later than that, GEOS is busy for about 9 s more | PASS | 2026-12-19 |
| C7 | The address stays silent (192.0.2.1) | Error message after about 10 s | FM-04 after 11 s, as C6 | PASS | 2026-12-19 |
| C8 | No NFS server on the computer: the connection is refused | Error message | FM-04 after 0.5 s | PASS | 2026-12-19 |
| C9 | The server refuses the connection, then allows it, and the user tries again at once | The drive opens | The drive opens in 0.8 s: nfs4 remembers only a server that does not answer | PASS | 2026-12-19 |
| C10 | Open a folder after 22 s without traffic | The folder opens | The folder opens in 0.5 s | PASS | 2026-12-19 |

## Connect and disconnect a drive

The file manager tool `netdrv` (`Library/FMTools/NetDrv`) changes the `[nfs]`
settings. GeoManager shows it in the Utilities menu, ISDesk in the menu of the
right mouse button on a file, folder or drive. GEOS must restart before a change
has an effect. The menu and the dialogs were tested in Basebox, T1, T2, T5 and T11
also in 86Box.

| ID | Case | Expected | Result | Status | Date |
|---|---|---|---|---|---|
| T1 | First drive, `GEOS.INI` has no NFS settings | Drive after the restart | `fs = nfs.geo` (EC: `nfsec.geo`), `drives` and `nameFlags` are written. `drives` with one drive is on one line without `{ }`, and the driver reads it. GEOS restarts from the dialog. The drive shows all 17 folders, EC and NC | PASS | 2026-12-19 |
| T2 | DOS names in lower case, then a new folder `Connect Test` | `nameFlags` 7 is in use | `connect_.000` with `@dirname.000` on the server | PASS | 2026-12-19 |
| T3 | All name options on | `nameFlags <drive> = 15` | As expected. An option that has no effect is disabled | PASS | 2026-12-19 |
| T4 | Empty name, `:` in the name, server `300.1.1.1` or `192.168.178`, folder without `/` | Error message, nothing written | Error message. The dialog opens again with the same entries | PASS | 2026-12-19 |
| T5 | Disconnect a drive, also the last one | Line and flags removed | `drives` and `nameFlags <drive>` are removed. The drive is there until the restart | PASS | 2026-12-19 |
| T6 | Name of a configured drive in other case (`geos`), name of a local drive (`c`) | Refused | Refused | PASS | 2026-12-19 |
| T7 | Disconnect a drive and connect one with the same name, without a restart | Permitted, old flags gone | As expected | PASS | 2026-12-19 |
| T8 | Nine drives in `GEOS.INI`, connect one more | Refused | Message: up to eight drives | PASS | 2026-12-19 |
| T9 | A line without `=` in `drives`, then disconnect it | Only this line removed | As expected. The line does not count as a drive | PASS | 2026-12-19 |
| T10 | A name of 31 and a folder of 200 characters, a hand-written line of 305 characters | Shown and removed | Shown (cut at the width of the list) and removed. The flags of the long line are removed too | PASS | 2026-12-19 |
| T11 | Disconnect a drive while its window is open, then restart | No crash | GEOS opens the window again and shows its message "The drive in which it was located no longer exists" (UI-19) | PASS | 2026-12-19 |
| T12 | Upstream installation (CI-latest NC, German, 6.0-beta1 NC) in Basebox, only `nfs.geo`, `nfs4.geo` and `netdrv.geo` added | The tools are in the menu, the drive opens | Correct, through the Host TCP/IP driver. First connect and restart tested with CI-latest NC only. 32 files copied to the server, 11 compared: same data, only unused bytes after the long name in the GEOS header are zero | PASS | 2026-12-20 |
| T13 | `[system] fs` in `GEOS.INI` repeats the drivers of the lower INI files | Each driver is used one time | Correct | PASS | 2026-12-20 |
| T14 | The three files are removed, the INI settings stay | GEOS starts | Correct, without the drive | PASS | 2026-12-20 |

## File data

| ID | Case | Expected | Result | Status | Date |
|---|---|---|---|---|---|
| D1 | Copy NFS to NFS, sizes 0, 511, 512, 513, 8191, 8192, 65537 bytes | Identical | Identical (`cmp`) | PASS | 2026-12-19 |
| D2 | Copy NFS to NFS, GEOS document of 608888 bytes | Identical | Identical (`cmp`) | PASS | 2026-12-19 |
| D3 | Copy NFS to NFS, GEOS program | Identical, with the long name | Identical, with the long name "EC Text Library". Before the correction the copy had the long name `TEXTEC.GEO`: the driver refused `FEA_NAME`, which `FileCopy` sets after it copies a program. The server name changes from `textec.geo` to `TEXTEC.GEO` | PASS | 2026-12-19 |
| D4 | Speed of a large copy | Near the network speed | About 2 KB/s. The driver waits 1 to 5 s in `SocketRecv` in the middle of an 8 KB read reply. The server sent all data. The cause is probably a lost packet between the 86Box NAT and GEOS. The NC build is not faster (1.7 KB/s). A real PC writes about 37 KB/s, see the last row of this table | FAIL | 2026-12-19 |
| D5 | Speed on a real PC: copy a 1 MB file from C: to NFS (386DX-25, 8 MB, Novell NE2000, NC build) | Near the network speed | About 28 s, 37 KB/s | PASS | 2026-12-19 |

## Names on the server, shown in GEOS

| ID | Case | Expected | Result | Status | Date |
|---|---|---|---|---|---|
| S1 | Folder name of exactly 32 characters | Shown in full | Shown in full | PASS | 2026-12-19 |
| S2 | Folder name longer than 32 characters (33, 46, 47) | Shown and usable | Cut to 32 characters with `~` and a hash. The folder opens, also when it contains another such folder | PASS | 2026-12-19 |
| S3 | Two folders with the same first 32 characters | Two different names | Different because of the hash | PASS | 2026-12-19 |
| S4 | UTF-8 umlauts (`Büro.txt`, `Übergrößenträger für Straßenbeläge 2026`) | Umlauts shown | Umlauts shown, the file opens. Before the correction: `B_ro~A259CC` | PASS | 2026-12-19 |
| S5 | Decomposed UTF-8 umlaut, emoji, Japanese, raw Latin-1 byte | A usable name | `_` and a hash | LIMIT | 2026-12-19 |
| S6 | Names that differ only in case (`Readme.txt`, `README.TXT`) | Each name opens its own file | Each name opens its own file. Before the correction both opened `README.TXT`. `NfsFindEntry` now takes the best match, not the first | PASS | 2026-12-19 |
| S7 | Characters `: * ? " \| ;`, `,`, `+`, leading space, trailing dot or space | Shown | Shown | PASS | 2026-12-19 |
| S8 | Backslash or tab in a name | A usable name | `_` and a hash | PASS | 2026-12-19 |
| S9 | `%` in a server name (`100%41.txt`) | Shown as on the server | `%41` is decoded, GEOS shows `100A.txt`. `50% off.txt` and `bad%zz.txt` are correct | LIMIT | 2026-12-19 |
| S10 | Hidden names (`.hidden`) | Not listed | Not listed | PASS | 2026-12-19 |
| S11 | DOS device names (`AUX`, `con.txt`) | Shown | Shown | PASS | 2026-12-19 |
| S12 | Symbolic links (file, folder, dangling, loop), FIFO | Valid links shown | No link is listed. The FIFO is not listed. Hard links are listed | LIMIT | 2026-12-19 |
| S13 | Folder with 1200 files | All shown | GEOS shows 520 and the message FM-18. The kernel limits `FileEnum` to one 64 KB block. This is not specific to NFS | LIMIT | 2026-12-19 |
| S14 | Empty folder | 0 items | 0 items | PASS | 2026-12-19 |
| S15 | 15 nested folders, each name 18 characters | Opens, or an error message | Levels 1 to 8 open. Level 9 stops GEOS with the system error KR-06. The same folders on drive C: stop GEOS at the same level, thus the NFS driver is not the cause | LIMIT | 2026-12-19 |
| S16 | Name in the DOS code page, as mars_nwe writes it (`B\232RO.TXT`), in one folder with `Büro.txt` in UTF-8 | Both names correct | `BÜRO.TXT` and `Büro.txt`, each opens its own content | PASS | 2026-12-19 |
| S17 | Name in ISO-8859-1 (`L\334TIN.TXT`) | A usable name | `_` and a hash. The driver cannot know this character set | LIMIT | 2026-12-19 |

## Headers, sizes and dates

| ID | Case | Expected | Result | Status | Date |
|---|---|---|---|---|---|
| A1 | File with only the 4 magic bytes, or 255 header bytes | Plain file | Plain file | PASS | 2026-12-19 |
| A2 | File of exactly 256 header bytes | GEOS file | GEOS file | PASS | 2026-12-19 |
| A3 | Header without a long name | Server name shown | Server name shown | PASS | 2026-12-19 |
| A4 | Header with 36 name characters and no end | Cut to 32 | Cut to 32 | PASS | 2026-12-19 |
| A5 | Two files with the same GEOS long name | Both can be used | Both are shown. From the source code: a lookup finds only the first | CODE | 2026-12-19 |
| A6 | Backslash in the GEOS long name | A usable name | Shown with the backslash, which is the GEOS path separator. GEOS cannot find the file: a copy of its folder stops with FM-02. Without this file the folder copies | LIMIT | 2026-12-19 |
| A7 | `@DIRNAME.000` empty, too short, or garbage | Server name shown | Server name shown | PASS | 2026-12-19 |
| A8 | Sizes 2 GB - 1, 2 GB, 4 GB - 1 | Exact size | Exact size | PASS | 2026-12-19 |
| A9 | Sizes 4 GB and 5 GB | A safe result | Shown as 4,294,967,295 bytes. Copying: not tested | LIMIT | 2026-12-19 |
| A10 | Dates before 1980 | 1980-01-01 | 1980-01-01 | PASS | 2026-12-19 |
| A11 | Date in 2038 | Correct | Correct | PASS | 2026-12-19 |
| A12 | Dates from 2106-02-07 on | Correct or the limit | Wrong: 2106 becomes 1998, 2110 becomes 2001 (32-bit overflow) | FAIL | 2026-12-19 |
| A13 | Time zone | Local time | GEOS shows UTC, one hour less than the server in winter | LIMIT | 2026-12-19 |

## Copies between drives with and without long file names

Without long file names, GEOS stores a folder as `SHORTDIR.000` and its long name
in `@DIRNAME.000`. The NFS driver always stores the long name as the server name.

| ID | Case | Expected | Result | Status | Date |
|---|---|---|---|---|---|
| L1 | C: to NFS, nested folders with `@DIRNAME.000` | Folder gets its long name on the server | Correct for `Testverzeichnis/Kapitel A/Sektion 1` and for a name of 32 characters. `@DIRNAME.000` is copied too | PASS | 2026-12-19 |
| L2 | C: to NFS, data | Identical | Identical, except that the bytes after the end of the long name in the header are cleared | PASS | 2026-12-19 |
| L3 | C: to NFS, umlauts in names (`Büro`, `PLAINÜ`, `GRÖßE.TXT`, `ÄäÖöÜüß`) | Readable on the server | Before the correction: stored as `%XX` (`B%9Fro`). New names are now in UTF-8, see M5 and M12. The copy from C: is not tested again | OPEN | 2026-12-19 |
| L4 | NFS to C:, folders with names of 32 and more characters, also nested | `SHORTDIR.000` and `@DIRNAME.000` | Correct (`PROJEKTU.000`, `PROJEKTU.001`). The long name on C: is the cut name with the hash, the full server name is lost | PASS | 2026-12-19 |
| L5 | NFS to C:, plain file with a name that is not 8.3 | The file is copied, or only this file is skipped | Message FM-10, then the whole copy stops. 2 of 10 items were copied | LIMIT | 2026-12-19 |
| L6 | C: to NFS and back to C:, with umlauts in long names and DOS names | Identical | All 21 files are identical. The names are correct. A folder without `@DIRNAME.000` gets one. Tested before the change to UTF-8 names, not tested again | PASS | 2026-12-19 |

## Access rights

| ID | Case | Expected | Result | Status | Date |
|---|---|---|---|---|---|
| P1 | Folder that the server does not let us read (mode 000) | Error message | Open: message FM-03 ("dir-noaccess cannot be accessed"), with the correction of C3; before, the window closed without a message. Copy: message FM-02 ("Could not find the requested folder") and the copy stops; an empty folder with this name stays at the destination. Before the correction the folder looked empty and a copy lost its content silently. The driver makes the check when GEOS enters the folder (`NfsCheckDir`), because `FileEnum` in the kernel loses the errors of all file system drivers. Necessary too: the correction of the error exit of `FileCopyMoveDir` in the file manager, which stopped GEOS with KR-06 | LIMIT | 2026-12-19 |
| P2 | File without read permission (mode 000), owner is the export user | Server decides | Readable: knfsd lets the owner read | PASS | 2026-12-19 |
| P3 | Read-only file (mode 444) | Read-only in GEOS | Copied to C: with the read-only attribute | PASS | 2026-12-19 |
| P4 | Read-only export: list, open and save a file | Open is possible, save gives an error | The file opens. Save gives "Unable to write to file", then DC-12. The file on the server does not change. DC-12 shows error #20, not #19 (write protected), because the text editor writes over the error code. "Discard Changes" lets the user close the file | PASS | 2026-12-19 |
| P5 | Read-only export: delete, rename, duplicate, create a folder | Error message, no change | FM-54 "This disk is write protected" each time. Nothing changes on the server | PASS | 2026-12-19 |

## Compatibility with files written through Samba

Older GEOS installations wrote to Linux servers through Samba and DOS. Their names
are upper-case 8.3 names with the long name in the header. In a real sample (289
items), 266 names are upper case and 23 contain lower-case letters.

| ID | Case | Expected | Result | Status | Date |
|---|---|---|---|---|---|
| M1 | Upper-case 8.3 folder with `@DIRNAME.000` | Long name shown | Long name shown. Tested with folders that the driver made in the same layout, not with files from a Samba server | PASS | 2026-12-19 |
| M2 | New files and folders with `nameFlags` 1 or 5 | Upper-case 8.3 names, long name in the header | `Meine Briefe` gives `MEINE_BR.000`, a second name with the same start gives `.001`, `Briefe` gives `BRIEFE`. The long names are in the header or in `@DIRNAME.000`. `GROSS` needs no `@DIRNAME.000` | PASS | 2026-12-19 |
| M3 | Same folder on three drives with `nameFlags` 1, 3 and 5 | 1: upper case only. 3: lower case only. 5: all | As expected | PASS | 2026-12-19 |
| M4 | New folder with `nameFlags` 3 | Lower-case names | `meine_br.000` with `@dirname.000` | PASS | 2026-12-19 |
| M5 | New folders `BÜRO`, `Größe` and `Meine Größen` with `nameFlags` 0, 5 and 13 | Correct in GEOS and on the server | 0: the same names in UTF-8. 5: `BÜRO`, `GRÖßE` and `MEINE_GR.000` in UTF-8. 13: the same 8.3 names in the DOS code page (`B\232RO`) | PASS | 2026-12-19 |
| M6 | Rename a folder with `nameFlags` 5 | Correct 8.3 name and long name | `GROSS` to `Ein langer Name`: `EIN_LANG.000` with a new `@DIRNAME.000`. `Meine Briefe 2` to `Meine Briefe 3`: stays `MEINE_BR.001` | PASS | 2026-12-19 |
| M7 | Rename that changes only the case (`Briefe` to `briefe`) | New name | FM-57. The file manager refuses this on all drives, because it finds the old name (`RenameWithOverwrite`) | LIMIT | 2026-12-19 |
| M8 | Delete a folder that contains a hidden file (`nameFlags` 1) | Error message, nothing lost | FM-17. The folder keeps its file and its long name: the driver writes `@DIRNAME.000` again | PASS | 2026-12-19 |
| M9 | Copy folders with long names, GEOS documents and lower-case files with `nameFlags` 5 | Identical | Identical. `s1.txt` becomes `S1.TXT` | PASS | 2026-12-19 |
| M10 | Copy a file without GEOS header and with a long name, `nameFlags` 5 | As on drive C: | FM-10, as on drive C:. Such a file has no header for the long name | PASS | 2026-12-19 |
| M11 | The tests M2, M6 and M9 with `nameFlags` 0 | Native long names | Native long names, no `@DIRNAME.000` | PASS | 2026-12-19 |
| M12 | Copy folders and GEOS documents with umlauts with `nameFlags` 5 | Identical | Identical. `Bürobrief` gives `BÜROBRIE.000`, a name with `Übergröß` at the start gives `ÜBERGRÖß.000` | PASS | 2026-12-19 |
| M13 | Hide names with umlauts: `nameFlags` 1 and 3 | Umlauts have a case too | 1 shows `ÜBER.TXT`, but not `über.txt` or `Aü.TXT`. 3 shows only `über.txt` | PASS | 2026-12-19 |

## Server stop and restart

| ID | Case | Expected | Result | Status | Date |
|---|---|---|---|---|---|
| R1 | Server restart between two operations | GEOS connects again | The next folder opens and a small copy is correct, without a message | PASS | 2026-12-19 |
| R2 | Open a folder that is not in the cache while the server is stopped | Error message, GEOS continues | Message FM-27 after 0.3 s. After the server starts again, the folders open | PASS | 2026-12-19 |
| R3 | Server stops in the middle of a copy | Error message, no damaged file | Message FM-27 after about 5 s. A cut file (29664 of 65537 bytes, the data is correct) stays on the server with its final name. The driver cannot delete it while the server is stopped | LIMIT | 2026-12-19 |
| R4 | Copy in the grace period after a server restart (90 s) | The driver waits, or a clear message | The driver tries again each 2 s, for 100 s at most. The copy continued 92 s after the server start and all files are identical. Other requests to NFS drives wait too. Before the correction: FM-56 and the copy stopped | PASS | 2026-12-19 |
| R5 | The same copy after the grace period | Identical files | All 3 files are identical | PASS | 2026-12-19 |

## Changes by other clients

| ID | Case | Expected | Result | Status | Date |
|---|---|---|---|---|---|
| N1 | A second client creates a folder | Open folder windows show it | Shown after about 6 s | PASS | 2026-12-19 |
| N2 | A server user deletes a file that is open in GEOS, then GEOS saves it | Error message, no text lost | "Unable to write to file", then DC-12. The text stays in the editor. The editor does not close until the user saves the text with a new name | PASS | 2026-12-19 |
| N3 | As N2, then Save As with the old name | The file is created again | DC-06 "already open", and an empty file stays on the server. Save As with a new name is correct; after it, the empty file was gone | FAIL | 2026-12-19 |
| N4 | A server user changes a file that is open in GEOS, then GEOS saves it | Warning, or the last writer wins | The last writer wins, without a message. The new content of the server user is lost. The file is correct and has the correct size | LIMIT | 2026-12-19 |
| N5 | Copy a folder into itself | Refused | GEOS refuses it with FM-06, nothing changes on the server | PASS | 2026-12-19 |

#ifndef __CONFIG_H
#define __CONFIG_H

#define GIF_EXPORT_WRITE_BUF_SIZE	8192
#define GIF_IMPORT_READ_BUF_SIZE	8192
#define GIF_MAX_LINE_BUF_SIZE	0xfff0UL	/* one block */
/* The kernel stops with a fatal error for a bitmap line of about 32 KB. */
#define GIF_MAX_BITMAP_LINE_SIZE	32512

#define GIF_EXPORT_HASH_TABLE_SUPPORT
#define GIF_EXPORT_HASH_TAB_SIZE	5003

#endif /* __CONFIG_H */
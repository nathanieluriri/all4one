#if defined(_WIN32)
#include "config_windows.h"
#else
#include "config_unix.h"
#undef HAVE_LINUX_FIEMAP_H
#undef HAVE_SYS_ACL_H
#undef HAVE_ACL_LIBACL_H
#undef HAVE_ATTR_XATTR_H
#undef HAVE_EXT2FS_EXT2_FS_H
#undef HAVE_WORKING_EXT2_IOC_GETFLAGS
#undef HAVE_ARC4RANDOM_BUF
#undef HAVE_LCHMOD
#undef HAVE_FUTIMESAT
#if defined(__ANDROID__)
#undef HAVE_NL_LANGINFO
#undef HAVE_LANGINFO_H
#undef HAVE_GETGRGID_R
#undef HAVE_GETGRNAM_R
#endif
#endif

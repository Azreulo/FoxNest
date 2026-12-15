#ifndef _INI_PARA_H_
#  define _INI_PARA_H_

#include <stdint.h>
#include <stdbool.h>
#include <windows.h>
#include <intrin.h>
#include <errno.h>

#define SYS_MALLOC(x) (HeapAlloc(GetProcessHeap(), HEAP_ZERO_MEMORY, (x)))
#define SYS_FREE(x)   (HeapFree(GetProcessHeap(), HEAP_ZERO_MEMORY, (x)), (x = NULL))

#define EXCLUDE_NUM 32
#define VALUE_LEN   128
#define BUFSIZE     (MAX_PATH * 2)
#define MAX_BUFF    1024
#define NAMES_LEN   64
#define SIZE_OF_NT_SIGNATURE sizeof(DWORD)

#define fzero(b, len) (__stosb((LPBYTE)(b), '\0', (len)))

#if defined(__GNUC__)
#define LIB_INLINE inline __attribute__((__gnu_inline__))
#else
#define LIB_INLINE __inline
#endif

typedef struct tagWNDINFO
{
    int   atom_str;
    int   key_mod;
    int   key_vk;
    DWORD hPid;
    HWND  hFF;
} WNDINFO, *LPWNDINFO;

typedef enum
{
    MOZ_UNKOWN = 0,
    MOZ_FIREFOX
} m_family;

#ifdef __cplusplus
extern "C" {
#endif

extern int e_browser_ver;
extern m_family e_browser;
extern char ini_portable_path[MAX_PATH + 1];
extern WCHAR xre_profile_path[MAX_BUFF];
extern WCHAR xre_profile_local_path[MAX_BUFF];
extern HMODULE dll_module;

#ifdef _LOGDEBUG
extern void __cdecl logmsg(const char *format, ...);
extern void WINAPI init_logs(void);
#endif

extern bool WINAPI wcreate_dir(LPCWSTR dir);
extern bool WINAPI path_to_absolute(LPWSTR lpfile, int str_len);
extern HWND WINAPI get_moz_hwnd(void);
extern bool WINAPI is_specialdll(uintptr_t callerAddress, LPCWSTR dll_file);
extern m_family WINAPI is_ff_official(int *pver);
extern bool WINAPI write_file(LPCWSTR appdt);
extern bool WINAPI check_arg(LPCWSTR warg, LPCWSTR sub1, LPCWSTR sub2);
extern bool WINAPI get_appdt_path(WCHAR *ini, int len);
extern bool WINAPI get_localdt_path(WCHAR *ini, int len);
extern bool WINAPI is_browser(void);
extern bool WINAPI ini_path_init(void);
extern errno_t wp_strncat(char *dst, const char *src, size_t number);
extern errno_t wp_wcsncat(wchar_t *dst, const wchar_t *src, size_t number);
extern bool is_mozclass(HWND hwnd, const WCHAR *exclass);
extern bool WINAPI no_gui_boot(void);

#ifdef __cplusplus
}
#endif

#endif

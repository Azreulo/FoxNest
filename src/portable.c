#include "general.h"
#include "bosskey.h"
#include "set_env.h"
#include "ini_parser.h"
#include "MinHook.h"
#include <shlobj.h>
#include <shlwapi.h>
#include <knownfolders.h>
#include <process.h>
#include <stdio.h>
#include <wchar.h>

#ifndef SHSTDAPI
#define SHSTDAPI STDAPI
#endif

#define HAS_BGT 0x2

typedef LPITEMIDLIST PIDLIST_ABSOLUTE;

SHSTDAPI SHILCreateFromPath(PCWSTR pszPath, PIDLIST_ABSOLUTE *ppidl, DWORD *rgfInOut);

typedef HRESULT (WINAPI *SHGetFolderPathWPtr)(HWND hwndOwner,
        int    nFolder,
        HANDLE hToken,
        DWORD  dwFlags,
        LPWSTR pszPath);
typedef HRESULT (WINAPI *SHGetSpecialFolderLocationPtr)(HWND hwndOwner,
        int nFolder,
        LPITEMIDLIST *ppidl);
typedef bool (WINAPI *SHGetSpecialFolderPathWPtr)(HWND hwndOwner,
        LPWSTR lpszPath,
        int    csidl,
        bool   fCreate);
typedef HRESULT (WINAPI *SHGetKnownFolderIDListPtr)(REFKNOWNFOLDERID rfid,
        DWORD            dwFlags,
        HANDLE           hToken,
        PIDLIST_ABSOLUTE *ppidl);
typedef HRESULT (WINAPI *SHGetKnownFolderPathPtr)(REFKNOWNFOLDERID rfid,
        DWORD            dwFlags,
        HANDLE           hToken,
        PWSTR            *ppszPath);

HMODULE dll_module = NULL;

static SHGetSpecialFolderLocationPtr sSHGetSpecialFolderLocationStub = NULL;
static SHGetSpecialFolderPathWPtr    sSHGetSpecialFolderPathWStub = NULL;
static SHGetKnownFolderIDListPtr     sSHGetKnownFolderIDListStub = NULL;
static SHGetKnownFolderPathPtr       sSHGetKnownFolderPathStub = NULL;
static SHGetFolderPathWPtr           sSHGetFolderPathWStub = NULL;
static uintptr_t                     m_target[8] = {0};

typedef void (*pointer_to_handler)();
typedef struct _dyn_link_desc
{
    const char *name;
    void *hook;
    pointer_to_handler *original;
} dyn_link_desc;

/*
 * setdll adds an import of ordinal #1 from FoxNest.dll. Keep exactly one
 * export so the injected import always resolves.
 */
__declspec(dllexport) int FoxNestEntry(void)
{
    return 0;
}

static bool
creator_hook(void *target, void *func, void **original)
{
    if (NULL != target && MH_CreateHook(target, func, original) == MH_OK)
    {
        return (MH_EnableHook(target) == MH_OK);
    }
    return false;
}

HRESULT WINAPI
HookSHGetSpecialFolderLocation(HWND hwndOwner, int nFolder, LPITEMIDLIST *ppidl)
{
    int folder = nFolder & 0xff;
    if (CSIDL_APPDATA == folder || CSIDL_LOCAL_APPDATA == folder)
    {
        LPITEMIDLIST pidlnew = NULL;
        HRESULT result = E_FAIL;
        switch (folder)
        {
        case CSIDL_APPDATA:
        {
            WCHAR appdata_path[MAX_PATH + 1] = {0};
            if (!get_appdt_path(appdata_path, MAX_PATH))
            {
                return result;
            }
            if (appdata_path[0] != L'\0')
            {
                result = SHILCreateFromPath(appdata_path, &pidlnew, NULL);
            }
            break;
        }
        case CSIDL_LOCAL_APPDATA:
        {
            WCHAR localdt_path[MAX_PATH + 1] = {0};
            if (!get_localdt_path(localdt_path, MAX_PATH))
            {
                break;
            }
            if (localdt_path[0] != L'\0' && wcreate_dir(localdt_path))
            {
                result = SHILCreateFromPath(localdt_path, &pidlnew, NULL);
            }
            break;
        }
        default:
            break;
        }
        if (result == S_OK)
        {
            *ppidl = pidlnew;
            return result;
        }
    }
    return sSHGetSpecialFolderLocationStub(hwndOwner, nFolder, ppidl);
}

HRESULT WINAPI
HookSHGetFolderPathW(HWND hwndOwner, int nFolder, HANDLE hToken,
                     DWORD dwFlags, LPWSTR pszPath)
{
    WCHAR dllname[VALUE_LEN + 1] = {0};
    uintptr_t dwCaller = (uintptr_t)_ReturnAddress();
    int folder = nFolder & 0xff;
    HRESULT ret = E_FAIL;

    GetModuleFileNameW(dll_module, dllname, VALUE_LEN);
    if (!(is_specialdll(dwCaller, L"*\\xul.dll") || is_specialdll(dwCaller, dllname)))
    {
        return sSHGetFolderPathWStub(hwndOwner, nFolder, hToken, dwFlags, pszPath);
    }
    switch (folder)
    {
    case CSIDL_APPDATA:
    {
        WCHAR appdata_path[MAX_PATH + 1] = {0};
        if (get_appdt_path(appdata_path, MAX_PATH) && appdata_path[0] != L'\0')
        {
            int num = _snwprintf(pszPath, MAX_PATH, L"%s", appdata_path);
            if (num > 0 && num < MAX_PATH)
            {
                ret = S_OK;
            }
        }
        break;
    }
    case CSIDL_LOCAL_APPDATA:
    {
        WCHAR localdt_path[MAX_PATH + 1] = {0};
        if (get_localdt_path(localdt_path, MAX_PATH) &&
            localdt_path[0] != L'\0' && wcreate_dir(localdt_path))
        {
            int num = _snwprintf(pszPath, MAX_PATH, L"%s", localdt_path);
            if (num > 0 && num < MAX_PATH)
            {
                ret = S_OK;
            }
        }
        break;
    }
    default:
        break;
    }
    if (S_OK != ret)
    {
        ret = sSHGetFolderPathWStub(hwndOwner, nFolder, hToken, dwFlags, pszPath);
    }
    return ret;
}

bool WINAPI
HookSHGetSpecialFolderPathW(HWND hwndOwner, LPWSTR lpszPath, int csidl, bool fCreate)
{
    uintptr_t dwCaller = (uintptr_t)_ReturnAddress();
    if (!is_specialdll(dwCaller, L"*\\xul.dll"))
    {
        return sSHGetSpecialFolderPathWStub(hwndOwner, lpszPath, csidl, fCreate);
    }
    return (HookSHGetFolderPathW(
            hwndOwner,
            csidl + (fCreate ? CSIDL_FLAG_CREATE : 0),
            NULL,
            0,
            lpszPath)) == S_OK;
}

HRESULT WINAPI
HookSHGetKnownFolderIDList(REFKNOWNFOLDERID rfid, DWORD dwFlags, HANDLE hToken, PIDLIST_ABSOLUTE *ppidl)
{
    if (IsEqualGUID(rfid, &FOLDERID_RoamingAppData))
    {
        return HookSHGetSpecialFolderLocation(NULL, CSIDL_APPDATA, ppidl);
    }
    if (IsEqualGUID(rfid, &FOLDERID_LocalAppData))
    {
        return HookSHGetSpecialFolderLocation(NULL, CSIDL_LOCAL_APPDATA, ppidl);
    }
    return sSHGetKnownFolderIDListStub(rfid, dwFlags, hToken, ppidl);
}

HRESULT WINAPI
HookSHGetKnownFolderPath(REFKNOWNFOLDERID rfid, DWORD dwFlags, HANDLE hToken, PWSTR *ppszPath)
{
    *ppszPath = NULL;
    if (IsEqualGUID(rfid, &FOLDERID_RoamingAppData))
    {
        WCHAR appdata_path[MAX_PATH + 1] = {0};
        if (!get_appdt_path(appdata_path, MAX_PATH))
        {
            return S_FALSE;
        }
        *ppszPath = CoTaskMemAlloc(sizeof(appdata_path));
        if (!*ppszPath)
        {
            return E_OUTOFMEMORY;
        }
        wcscpy(*ppszPath, appdata_path);
        PathRemoveBackslashW(*ppszPath);
        return S_OK;
    }
    if (IsEqualGUID(rfid, &FOLDERID_LocalAppData) || IsEqualGUID(rfid, &FOLDERID_ProgramData))
    {
        WCHAR localdt_path[MAX_PATH + 1] = {0};
        if (!get_localdt_path(localdt_path, MAX_PATH))
        {
            return S_FALSE;
        }
        *ppszPath = CoTaskMemAlloc(sizeof(localdt_path));
        if (!*ppszPath)
        {
            return E_OUTOFMEMORY;
        }
        wcscpy(*ppszPath, localdt_path);
        PathRemoveBackslashW(*ppszPath);
        return S_OK;
    }
    return sSHGetKnownFolderPathStub(rfid, dwFlags, hToken, ppszPath);
}

static void
init_portable(void)
{
#define DLD(s, h) {#s, (void*)(Hook##s), (pointer_to_handler*)(void*)(&h)}
    if (!_wgetenv(L"LIBPORTABLE_SETUP_DEFINED") &&
        ini_read_int("General", "Portable", ini_portable_path, true) > 0)
    {
        HMODULE shell32;
        int i;
        const dyn_link_desc api_tables[] =
        {
              DLD(SHGetSpecialFolderLocation, sSHGetSpecialFolderLocationStub)
            , DLD(SHGetFolderPathW, sSHGetFolderPathWStub)
            , DLD(SHGetSpecialFolderPathW, sSHGetSpecialFolderPathWStub)
            , DLD(SHGetKnownFolderIDList, sSHGetKnownFolderIDListStub)
            , DLD(SHGetKnownFolderPath, sSHGetKnownFolderPathStub)
        };
        int func_num = sizeof(api_tables) / sizeof(api_tables[0]);

        if ((shell32 = GetModuleHandleW(L"shell32.dll")) == NULL)
        {
        #ifdef _LOGDEBUG
            logmsg("GetModuleHandleW(shell32.dll) failed\n");
        #endif
            return;
        }
        if (!m_target[0])
        {
            for (i = 0; i < func_num; i++)
            {
                m_target[i] = (uintptr_t)GetProcAddress(shell32, api_tables[i].name);
            }
            for (i = 0; i < func_num && m_target[i] != 0; i++)
            {
                creator_hook((void*)m_target[i], api_tables[i].hook, (void **)api_tables[i].original);
            }
        }
    }
#undef DLD
}

static void
window_hooks(void)
{
    ini_cache plist = iniparser_create_cache(ini_portable_path, false, true);
    if (plist)
    {
        if (inicache_read_int("General", "Bosskey", &plist) > 0)
        {
            CloseHandle((HANDLE)_beginthreadex(NULL, 0, &bosskey_thread, NULL, 0, NULL));
        }
        iniparser_destroy_cache(&plist);
    }
}

void
undo_it(void)
{
    uninstall_bosskey();
    MH_Uninitialize();
#ifdef _LOGDEBUG
    logmsg("[%lu] all clean!\n", GetCurrentProcessId());
#endif
}

static bool
init_hook_data(uint32_t mask)
{
    WCHAR appdt[MAX_PATH] = {0};
    WCHAR *restart = NULL;

    if (!ini_path_init())
    {
    #ifdef _LOGDEBUG
        logmsg("ini_path_init() return false!\n");
    #endif
        return false;
    }
    if (!get_appdt_path(appdt, MAX_PATH))
    {
    #ifdef _LOGDEBUG
        logmsg("get_appdt_path() return false!\n");
    #endif
        return false;
    }
    if (MH_Initialize() != MH_OK)
    {
    #ifdef _LOGDEBUG
        logmsg("MH_Initialize failed!\n");
    #endif
        return false;
    }
    if (mask & HAS_BGT)
    {
        init_portable();
        return false;
    }
    restart = _wgetenv(L"MOZ_APP_RESTART");
    if (restart || !_wgetenv(L"LIBPORTABLE_FILEIO_DEFINED"))
    {
        write_file(appdt);
    }
    if (!_wgetenv(L"LIBPORTABLE_SETENV_DEFINED"))
    {
        setenv_tt();
    }
    init_portable();
    if (restart)
    {
        _wputenv(L"MOZ_APP_RESTART=");
    }
    return true;
}

static bool
child_proces_if(uint32_t *pmask)
{
    bool ret = false;
    int count = 0;
    LPWSTR *args = CommandLineToArgvW(GetCommandLineW(), &count);

    if (args == NULL)
    {
        return false;
    }
    for (int i = 1; i < count; ++i)
    {
        if (check_arg(args[i], L"backgroundtask", NULL))
        {
            if (pmask)
            {
                *pmask |= HAS_BGT;
            }
            break;
        }
        if ((ret = check_arg(args[i], L"contentproc", L"parentBuildID")))
        {
            break;
        }
    }
    LocalFree(args);
    return ret;
}

void
do_it(void)
{
    uint32_t mask = 0;

    if (_wgetenv(L"LIBPORTABLE_WONT_EANBLED"))
    {
        return;
    }
    e_browser = is_ff_official(&e_browser_ver);
    if (e_browser == MOZ_UNKOWN)
    {
        return;
    }
    if (child_proces_if(&mask))
    {
        return;
    }
    if (init_hook_data(mask) && !no_gui_boot())
    {
        window_hooks();
    }
}

#ifdef __cplusplus
extern "C" {
#endif

BOOL WINAPI
DllMain(HINSTANCE hModule, DWORD dwReason, LPVOID lpvReserved)
{
    switch (dwReason)
    {
    case DLL_PROCESS_ATTACH:
        dll_module = (HMODULE)hModule;
        DisableThreadLibraryCalls(hModule);
    #ifdef _LOGDEBUG
        init_logs();
    #endif
        do_it();
        break;
    case DLL_PROCESS_DETACH:
        undo_it();
        break;
    case DLL_THREAD_ATTACH:
        break;
    case DLL_THREAD_DETACH:
        break;
    default:
        return false;
    }
    return true;
}

#ifdef __cplusplus
}
#endif

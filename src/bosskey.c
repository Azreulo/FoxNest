#include "general.h"
#include "ini_parser.h"
#include <string.h>
#include <ctype.h>
#include <shlwapi.h>

static int g_atom = 0;
static uint32_t bosskey_id = 0;

bool
init_bosskey(const LPWNDINFO pinfo)
{
    WCHAR atom[8 + 1] = {0};
    if (!get_moz_hwnd())
    {
        return false;
    }
    _ui64tow(pinfo->hPid, atom, 10);
    pinfo->atom_str = GlobalAddAtomW(atom) - 0xC000;
    return RegisterHotKey(NULL, pinfo->atom_str, pinfo->key_mod, pinfo->key_vk);
}

int CALLBACK
find_chwnd(HWND hwnd, LPARAM lParam)
{
    LPWNDINFO pinfo = (LPWNDINFO)lParam;
    DWORD dwPid = 0;
    GetWindowThreadProcessId(hwnd, &dwPid);
    if ((dwPid == pinfo->hPid) && dwPid && IsWindowVisible(hwnd))
    {
        if (is_mozclass(hwnd, L"MozillaDialogClass"))
        {
            ShowWindow(hwnd, SW_HIDE);
        }
    }
    else if ((dwPid == pinfo->hPid) && dwPid && !IsWindowVisible(hwnd))
    {
        if (is_mozclass(hwnd, L"MozillaDialogClass"))
        {
            SetWindowPos(hwnd, HWND_TOP, 0, 0, 0, 0, 3);
            ShowWindow(hwnd, SW_SHOW);
            if (IsIconic(hwnd))
            {
                ShowWindow(hwnd, SW_RESTORE);
            }
        }
    }
    return true;
}

/* * * ** ** ** ** ** ** ** ** ** ** ** ** ** ** ** ** ** ** ** ** ** ** ** ** ** ** ** ** **
 * 解析修饰键名称, 返回 MOD_* 标志, 无法识别返回 0
 */
static int
parse_modifier(const char *token)
{
    if (_stricmp(token, "CTRL") == 0 || _stricmp(token, "CONTROL") == 0)
    {
        return MOD_CONTROL;
    }
    if (_stricmp(token, "ALT") == 0)
    {
        return MOD_ALT;
    }
    if (_stricmp(token, "SHIFT") == 0)
    {
        return MOD_SHIFT;
    }
    if (_stricmp(token, "WIN") == 0 || _stricmp(token, "WINDOWS") == 0)
    {
        return MOD_WIN;
    }
    return 0;
}

/* * * ** ** ** ** ** ** ** ** ** ** ** ** ** ** ** ** ** ** ** ** ** ** ** ** ** ** ** ** **
 * 解析主键名称: 支持单字符(A-Z / 0-9 / 符号键)、F1-F24、常用功能键名,
 * 以及兼容旧配置的十进制虚拟键码
 */
static int
parse_key(const char *token)
{
    static const struct { const char *name; int vk; } key_table[] = {
        {"ESC", VK_ESCAPE},           {"TAB", VK_TAB},
        {"SPACE", VK_SPACE},          {"ENTER", VK_RETURN},
        {"RETURN", VK_RETURN},        {"BACKSPACE", VK_BACK},
        {"BKSP", VK_BACK},            {"HOME", VK_HOME},
        {"END", VK_END},              {"PGUP", VK_PRIOR},
        {"PGDN", VK_NEXT},            {"INS", VK_INSERT},
        {"INSERT", VK_INSERT},        {"DEL", VK_DELETE},
        {"DELETE", VK_DELETE},        {"PAUSE", VK_PAUSE},
        {"PRTSC", VK_SNAPSHOT},       {"PRINTSCREEN", VK_SNAPSHOT},
        {"LEFT", VK_LEFT},            {"RIGHT", VK_RIGHT},
        {"UP", VK_UP},                {"DOWN", VK_DOWN},
        {"`", VK_OEM_3},              {"~", VK_OEM_3},
        {"-", VK_OEM_MINUS},          {"=", VK_OEM_PLUS},
        {"[", VK_OEM_4},              {"]", VK_OEM_6},
        {"\\", VK_OEM_5},             {";", VK_OEM_1},
        {"'", VK_OEM_7},              {",", VK_OEM_COMMA},
        {".", VK_OEM_PERIOD},         {"/", VK_OEM_2}
    };
    char upper[32] = {0};
    size_t len = strlen(token);
    bool all_digits = true;
    int num;
    if (len == 0 || len >= sizeof(upper))
    {
        return 0;
    }
    for (size_t i = 0; i < len; ++i)
    {
        upper[i] = (char)toupper((unsigned char)token[i]);
        if (!isdigit((unsigned char)token[i]))
        {
            all_digits = false;
        }
    }
    if (all_digits)
    {   /* 兼容旧写法: 十进制虚拟键码 */
        num = atoi(token);
        return (num > 0 && num < 0xFF) ? num : 0;
    }
    if (len == 1)
    {
        char c = upper[0];
        if ((c >= 'A' && c <= 'Z') || (c >= '0' && c <= '9'))
        {
            return c;
        }
    }
    if (upper[0] == 'F' && len >= 2 && len <= 3)
    {   /* F1 - F24 */
        num = atoi(upper + 1);
        if (num >= 1 && num <= 24)
        {
            return VK_F1 + num - 1;
        }
    }
    for (size_t i = 0; i < sizeof(key_table)/sizeof(key_table[0]); ++i)
    {
        if (strcmp(upper, key_table[i].name) == 0)
        {
            return key_table[i].vk;
        }
    }
    return 0;
}

void
set_hotkey(LPWNDINFO pinfo)
{
    char *lpstr = NULL;
    pinfo->key_mod = MOD_CONTROL | MOD_SHIFT;   /* 默认 Ctrl+Shift+~ */
    pinfo->key_vk  = VK_OEM_3;                  /* ~ 键 */
    if (ini_read_string("attach", "Hotkey", &lpstr, ini_portable_path, true) && lpstr)
    {
        char *p = lpstr;
        int  key_mod = 0;
        int  key_vk  = 0;
        bool valid = true;
        /* 解析可读名称写法, 如 Alt+Q / Ctrl+~ / Ctrl+Shift+F1 */
        while (p != NULL && *p != '\0')
        {
            char *sep = strchr(p, '+');
            size_t n = sep ? (size_t)(sep - p) : strlen(p);
            char  token[32] = {0};
            int   value;
            while (n > 0 && (p[0] == ' ' || p[0] == '\t'))
            {
                ++p;
                --n;
            }
            while (n > 0 && (p[n-1] == ' ' || p[n-1] == '\t'))
            {
                --n;
            }
            if (n == 0 || n >= sizeof(token))
            {
                valid = false;
                break;
            }
            strncpy(token, p, n);
            value = parse_modifier(token);
            if (value != 0)
            {
                key_mod |= value;
            }
            else if ((value = parse_key(token)) > 0)
            {
                if (key_vk != 0)
                {   /* 主键只能有一个 */
                    valid = false;
                    break;
                }
                key_vk = value;
            }
            else
            {
                valid = false;
                break;
            }
            p = sep ? sep + 1 : NULL;
        }
        if (valid && key_mod != 0 && key_vk != 0)
        {
            pinfo->key_mod = key_mod;
            pinfo->key_vk  = key_vk;
        }
        free(lpstr);
    }
}

uint32_t WINAPI
get_bosskey_id(void)
{
    return bosskey_id;
}

void WINAPI
uninstall_bosskey(void)
{
    if (bosskey_id)
    {
        bosskey_id = 0;
    }
    if (g_atom)
    {
        UnregisterHotKey(NULL, g_atom);
        GlobalDeleteAtom((ATOM)(g_atom + 0xC000));
        g_atom = 0;
    }
}

unsigned WINAPI
bosskey_thread(void *lparam)
{
    if (e_browser > MOZ_UNKOWN && is_browser())
    {
        WNDINFO  ff_info = {0};
        ff_info.hPid = GetCurrentProcessId();
        bosskey_id = GetCurrentThreadId();
        set_hotkey(&ff_info);
        if (init_bosskey(&ff_info))
        {
            MSG msg;
            g_atom = ff_info.atom_str;
            while (TRUE) 
            {
                if (PeekMessage(&msg, NULL, 0, 0, PM_REMOVE))
                {
                    if (msg.message == WM_QUIT)
                    {
                        break;
                    }
                    TranslateMessage(&msg);
                    DispatchMessage(&msg);
                    EnumWindows(find_chwnd, (LPARAM)&ff_info);
                }
                else 
                {
                    SleepEx(20, FALSE);
                }
            }
       #ifdef _LOGDEBUG
           logmsg("bosskey_thread exit ...\n");
       #endif
        }
    }
    return 0;
}

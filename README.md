# FoxNest

Portable runtime for **official Firefox / Firefox ESR (Windows)**, based on [adonais/libportable](https://github.com/adonais/libportable) (BSD).

## Scope

FoxNest is a trimmed fork focused on official Firefox / ESR **132 or newer**.
Only the following features are kept:

| Feature | Description |
|---|---|
| Portable | Redirect `AppData` / `LocalAppData` / `ProgramData` into the browser directory (`../Profiles`); config and cache stay with the browser |
| Bosskey | Global hotkey to hide/restore Firefox windows |
| `[Env]` section | Inject environment variables from `FoxNest.ini` |

Everything else from upstream (SafeEx / whitelist, ProxyExe, OnTabs, update/upcheck, UBO installer, aria2/download takeover, DisableScan, multi-browser support and the tete CPU helpers) has been removed from the source and build.

## Usage

1. Download the latest `FoxNest-YYYYMMDD` artifact from GitHub Actions (date is Beijing time).
2. Extract the artifact. It contains:
   - `x64\FoxNest.dll` and `x86\FoxNest.dll`
   - `inject.cmd`
   - `FoxNest(example).ini`
   - `Tools\setdll32.exe` and `Tools\setdll64.exe`
3. Close all Firefox windows and run `inject.cmd`:
   - `inject.cmd` auto-detects Firefox from the script directory, its parent / sibling `Firefox` folders, the Windows registry, and the default install paths.
   - `inject.cmd "C:\Program Files\Mozilla Firefox"` targets a specific directory.
   - The script reads the Firefox version and PE architecture, validates the matching `FoxNest.dll`, backs up `mozglue.dll`, and injects the DLL. Re-running it is safe and upgrades the injected DLL.
   - Run from an elevated prompt if Firefox is installed under `Program Files`.
   - The script pauses at the end so double-click users can read the result. Set `FOXNEST_NO_PAUSE=1` to disable the pause for unattended runs.
4. Uninstall with `inject.cmd /u` (restores `mozglue.dll.bak`).

The script only accepts official Firefox / Firefox ESR with `ProductName` = `Firefox` and rejects versions older than 132 and ARM64 builds.

> Antivirus software may flag import-table modification. Use at your own risk.

## Configuration

`FoxNest.dll` reads `FoxNest.ini` next to `mozglue.dll`. The script creates it from the template on first run:

```ini
[General]
Portable=1
PortableDataPath=../Profiles
Bosskey=1

[Env]
TmpDataPath=

[attach]
Hotkey=Alt+Q
```

`Bosskey=1` enables the global hotkey. The `Hotkey` value accepts readable names:

- Modifiers: `Ctrl`, `Alt`, `Shift`, `Win` (at least one)
- Keys: `A-Z`, `0-9`, `F1-F24`, named keys (`Esc`, `Tab`, `Space`, `Enter`, `Home`, `End`, `PgUp`, `PgDn`, `Ins`, `Del`, `Left`, `Right`, `Up`, `Down`, `Prtsc`, `Pause`) and symbol keys (`` ` `` `~` `-` `=` `[` `]` `\` `;` `'` `,` `.` `/`)
- Legacy decimal virtual-key combinations are still accepted.
- The default hotkey is `Ctrl+Shift+~`.

## Build

Local build (Visual Studio 2015+ or newer developer prompt, x64 or x86):

```bat
nmake -f Makefile.msvc clean
nmake -f Makefile.msvc
```

Output: `Release64\FoxNest.dll` or `Release32\FoxNest.dll`.

The GitHub Actions workflow builds both architectures **manually** through
`workflow_dispatch`. It does not build automatically on push or on a schedule.

Each build uploads an artifact named `FoxNest-YYYYMMDD`, retained for 60 days.

## Upstream

```bash
git remote add upstream https://github.com/adonais/libportable.git
git fetch upstream
```

The upstream base used for this fork is recorded by the repository history.

## License

BSD, see `COPYING.BSD`. All credit for the original runtime goes to [adonais](https://github.com/adonais).

The bundled `setdll32.exe` / `setdll64.exe` tools come from [adonais/setdll](https://github.com/adonais/setdll) (MIT); see `tools/setdll/LICENSE.md`.

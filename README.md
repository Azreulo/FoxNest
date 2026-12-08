# FoxNest

Portable runtime for **Firefox / Firefox ESR (Windows)**, based on [adonais/libportable](https://github.com/adonais/libportable) (BSD).

## Scope

FoxNest is a trimmed fork with a narrow focus — **only the official Firefox / latest ESR is supported**. Releases follow upstream Firefox ESR updates.

Kept features:

| Feature | Description |
|---|---|
| Portable | Redirect `AppData` / `LocalAppData` / `ProgramData` into the browser directory (`../Profiles`), config & cache stay with the browser |
| Bosskey | Global boss hotkey to hide/restore Firefox windows |
| `[Env]` section | Auto-inject environment variables from `FoxNest.ini` |

Removed (compared to upstream): SafeEx / process whitelist, ProxyExe (external process), OnTabs, aria2c download takeover, UBO installer, Iceweasel auto-update, Zen / LibreWolf / SkyKaKapo / Iceweasel support.

## Usage

1. Get the `FoxNest-binaries` artifact from the GitHub Action (contains `x64\FoxNest.dll`, `x86\FoxNest.dll`, `inject.cmd`, `FoxNest(example).ini`) and the injection tools `setdll32.exe` / `setdll64.exe` ([SourceForge Tools](https://sourceforge.net/projects/libportable/files/Tools/)).
2. Put `inject.cmd`, `setdll32/64.exe`, and the `x64\` / `x86\` folders in one place.
3. Run `inject.cmd <Firefox目录>` — it detects the Firefox architecture from the PE header and injects the matching `FoxNest.dll` into `mozglue.dll`, then creates `FoxNest.ini` on first run.
4. Uninstall with `inject.cmd /u` (restores the `mozglue.dll.bak` backup).

> Close Firefox before injecting. Antivirus software may flag import-table modification — use at your own risk.

## Configuration

`FoxNest.dll` reads `FoxNest.ini` next to `mozglue.dll`. A template is auto-created (`FoxNest(example).ini`). Bosskey hotkey accepts readable names:

```ini
[General]
Portable=1
PortableDataPath=../Profiles
Bosskey=1

[attach]
Hotkey=Alt+Q
```

Modifiers: `Ctrl` `Alt` `Shift` `Win` (at least one). Keys: `A-Z`, `0-9`, `F1-F24`, named keys (`Esc` `Tab` `Space` `Enter` `Home` `End` `PgUp` `PgDn` `Ins` `Del` `Left` `Right` `Up` `Down` `Prtsc` `Pause`), symbol keys (`` ` `` `~` `-` `=` `[` `]` `\` `;` `'` `,` `.` `/`). Decimal virtual key codes (old format) are still accepted. Default: `Ctrl+Shift+~`.

## Build

Local (VS 2015+ command prompt):

```bat
nmake -f Makefile.msvc clean
nmake -f Makefile.msvc
```

Output: `Release64\FoxNest.dll` (or `Release32\FoxNest.dll` with an x86 prompt) — both architectures share the same `FoxNest.dll` name, separated by output directory.

Or just push to `master` — the GitHub Action builds both architectures on Windows and publishes the `FoxNest-binaries` artifact.

## Sync with upstream

```bash
git remote add upstream https://github.com/adonais/libportable.git
git fetch upstream && git merge upstream/master
```

## License

BSD, see `COPYING.BSD`. All credit for the original runtime goes to [adonais](https://github.com/adonais).

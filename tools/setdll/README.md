# setdll

This folder vendors `setdll32.exe` and `setdll64.exe` from
[adonais/setdll](https://github.com/adonais/setdll) release `v1.4`.

They are used by `inject.cmd` to add `FoxNest.dll` to the import table of
`mozglue.dll`. The binaries are redistributed under the MIT license; see
`LICENSE.md`.

SHA256:

```text
9F0832FE2862388A34A9724AE791357D6E0954AE15AE9B145047DD8C633EF07E  setdll32.exe
CF87799D4198A6CB28D4E459DF9FF268DEAE301E6759F3C52D26DFBC3B96D847  setdll64.exe
```

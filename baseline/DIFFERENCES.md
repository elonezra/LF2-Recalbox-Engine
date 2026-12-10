# Deployed runtime compared with the source repository

| Area | Observed difference |
| --- | --- |
| Engine | Git contains patched C++ source. Deployment contains the ARM64 ELF. A fresh build at the pinned revision reproduced the deployed bytes. |
| Lua and launchers | All 51 deployed Lua sources and both Python launch files are byte-identical to their equivalents in the pinned source tree. This baseline snapshot masks one wildcard bind literal in its documentation copy. |
| Libraries | Deployment supplies the SDL/FFmpeg runtime files. Recalbox supplies the remaining mapped dependencies. The repository excludes the binary libraries and records their hashes and runtime identities. |
| Data and fonts | Deployment includes `assets.zip`, stock installer data, artwork and two upstream fonts. The source export omits these payloads. The deployment hashes are recorded for the runtime inputs. |
| Configuration | The bundled default matches the deployment package. The live save configuration contains user preferences and runtime window state and has a different hash. This baseline stores sanitized copies. Shared controller identities and full system registration are private backup contents. |
| Generated files | Deployment additionally contains a Python import cache, runtime logs, lock file and local diagnostic output. The Git snapshot includes a directory listing and sanitized copies of the two live session logs. |
| Deployment artifacts | The ZIP, game data, artwork, fonts and private restorable backup are held outside Git. The original ZIP and backup digests are documented for verification. |

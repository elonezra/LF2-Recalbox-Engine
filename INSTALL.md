# Little Fighter All In Ultimate for Recalbox on Pi 5

These instructions describe a locally assembled installation bundle. This source repository does not contain that ZIP or its game data. See [README.md](README.md) for inputs.

The ZIP includes the native AArch64 port, original mod data and ranked portraits, a pinned LF2 v2.0a installer used as a data source, and the local controller configuration. The launcher uses the Recalbox AArch64 loader, PipeWire where available, and its own save directory.

## Install from the ZIP

Extract the outer ZIP on a computer with write access to the Recalbox SMB SHARE. Keep the inner `assets.zip` inside the port directory.

Run `python3 install.py /path/to/Recalbox-share` from the extracted directory. A Windows SMB mount can also be passed using its drive path and the local Python command. The script copies the port, backs up any existing system list, and adds the provided register entry while preserving other entries. It stops if the new port is already present.

For manual installation, copy the `lf2-all-in-ultimate` directory to `roms/ports` via SMB. Back up `system/.emulationstation/systemlist.xml`, then insert the contents of `ultimate-system.xml` immediately before its closing `</systemList>` tag. If there is no custom system list yet, create one with a `<systemList>` root and insert the fragment inside it. Restart EmulationStation after exiting any active game. The Ports entry is named **Little Fighter All In Ultimate**.

## Controls and diagnostics

Use the D-pad to navigate, the south face button to confirm the first launcher menu, and the mapped Attack button to confirm in the game. The inherited layout maps Attack to Xbox X / PlayStation Square, Jump to A / Cross, and Defend to B / Circle. In character selection, Left and Right step by one and Up and Down step by twenty. Hotkey + Start uses the controller's buttons as configured in Recalbox.

The save directory is `saves/ports/lf2-all-in-ultimate`. It contains the active controller config and `game.log` and `launcher.log`. The launcher has a `--check` option for verifying binary dependencies. The package's `diagnostics` directory contains the deployment and headless QA findings.

## Roll back

1. Exit the Ultimate port.
2. Back up the current custom system list. Remove the `<system>` element whose name is `lf2allinultimate`. If the custom system list still matches the post-install version and no other system registrations have changed, you can instead restore the pre-install copy.
3. Move `roms/ports/lf2-all-in-ultimate` out of the Ports directory. Move its save directory separately if you want to reset its configuration.
4. Restart EmulationStation. The original LF2 and GTA registrations are independent of this entry.

On the deployed Pi the pre-install list is `system/.emulationstation/systemlist.pre-lf2-all-in-ultimate.xml`.

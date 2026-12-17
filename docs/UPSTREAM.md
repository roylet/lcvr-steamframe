# Getting the fixes upstream

The aim is to make this repo unnecessary. There are three places to fix things.

## 1. LCVR (DaXcess/LCVR, GPL-3.0): issue first, then a PR

Open an issue before sending a PR, to check that DaXcess wants ARM support in LCVR itself. Proposed PR:

- **Opt-in config `Compatibility.NoNativePatches`** (or auto-detect FEX: under Wine, `HKCU\Software\Wine` plus `/proc/cpuinfo` on Z:\ shows an aarch64 host). When it is on, don't apply `CursorPatches`/`CameraPatches`; use the managed `Terminal.Update` transpiler and the per-frame camera check from `loader/Loader.cs` instead.
- **Ghost/elevator fix** (`OnShipHasLeft`). This is probably not ARM-specific: ghost mode sets `isPlayerControlled`, so the game can parent the ghost to the mine elevator. Ask whether PC players have seen the NullReferenceException flood in `VRHUD.LateUpdate` after dying on the elevator.
- FPTS can't be fixed inside LCVR. LCVR's preload patcher could add the `ScriptingAssemblies.json` entries itself (they take effect on the next launch), or the README could document it.

Draft issue:

> **Title:** Steam Frame (ARM/FEX): native-method Harmony patches crash; FPTS hangs (working workaround inside)
>
> On the Steam Frame, Lethal Company runs under Proton + FEX (x86-64 emulation on aarch64). With LCVR 1.5.0 + BepInExPack 5.4.2305:
> 1. FixPluginTypesSerialization hangs at startup. Workaround: list `LCVR.dll` and `Unity.XR.Interaction.Toolkit.dll` in `ScriptingAssemblies.json` (type 16) so Unity loads them itself.
> 2. Harmony patches on Unity native/icall methods (`CursorPatches`, `CameraPatches`) overflow the stack when the main menu loads; MonoMod's native detours recurse under FEX. Skipping those two classes and doing the camera fix with a transpiler on `Terminal.Update` works: full game, items, terminal and VR keyboard.
> 3. Possibly not ARM-specific: when a dead player's ghost is on the mine elevator as the ship leaves, the player object is destroyed with the moon and `VRHUD.LateUpdate` throws every frame.
>
> Code: https://github.com/roylet/lcvr-steamframe (`loader/Loader.cs`). Would you accept a PR adding an opt-in "no native patches" mode, and a fix for (3)?

## 2. FEX-Emu (the real root cause)

Both FEX problems hit every BepInEx/Harmony mod on the Frame, not just LCVR. Report them to FEX-Emu/FEX with a minimal repro: a one-line BepInEx plugin that Harmony-patches a native method such as `UnityEngine.Cursor.set_lockState`, plus FPTS alone. Give the FEX version from the Frame's SteamOS build, the Proton version and the stack-overflow log. This needs a few more debugging sessions on the device to pin down.

## 3. Thunderstore (optional)

Mod managers (r2modman, Gale) are x86-only and don't run on the Frame, so a Thunderstore package would mostly help people running a manager through FEX. Since the loader now repairs `ScriptingAssemblies.json` itself, a package "LCVR_SteamFrame" that depends on LCVR could work: it would ship the loader, plus a preload patcher that moves LCVR out of `plugins/`. Do this only if the LCVR route above is declined.

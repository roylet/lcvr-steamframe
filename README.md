# Lethal Company VR on the Steam Frame

Plays [LCVR](https://github.com/DaXcess/LCVR) (DaXcess) on the **Steam Frame**. The Frame runs the x86 game through Proton and FEX (x86 emulation on ARM). The normal mod setup crashes or hangs there; this project works around that.

Not affiliated with Valve, Zeekerss or DaXcess. All credit for the VR mod goes to LCVR. This repo only holds an installer and a small compatibility plugin.

## Install

On the Frame, in Desktop mode, open Konsole and run:

```bash
curl -fsSLO https://github.com/roylet/lcvr-steamframe/releases/latest/download/install.sh
bash install.sh
```

Tested on a Steam Frame (SteamOS 0.5.11, Proton 11.0 ARM64, SteamVR 2.19.5) with Lethal Company build 22825947.

Then, once, in Steam: **Lethal Company → Properties → General → Launch options**:

```
WINEDLLOVERRIDES="winhttp=n,b" %command%
```

Start the game from SteamVR. To play flat with the mods loaded, use `WINEDLLOVERRIDES="winhttp=n,b" %command% --disable-vr`.

The installer downloads pinned, checksum-verified copies of **BepInExPack 5.4.2305** and **LCVR 1.5.0** from Thunderstore. It changes only files in the game folder (no root), and it writes a backup to `~/.local/state/lcvr-steamframe/` first.

| Command | What it does |
|---|---|
| `bash install.sh` | install or update |
| `bash install.sh status` | show what is installed |
| `bash install.sh repair` | re-add LCVR to `ScriptingAssemblies.json` |
| `bash install.sh uninstall [--all]` | remove VR (`--all`: also BepInEx), then clear the launch option |

**After a game update or "Verify integrity":** Steam resets `ScriptingAssemblies.json`. The loader notices and fixes it, so the first launch is flat and VR works again from the second launch. You can also run `bash install.sh repair`.

## Controls

The game sees the Frame controllers as Oculus Touch controllers, so LCVR's default Touch bindings apply. The bumpers and d-pad can't be mapped yet; native Frame controller support is planned ([docs/FRAME-CONTROLLERS.md](docs/FRAME-CONTROLLERS.md)).
- Interact: point and pull the right trigger or grip.
- Use item: right trigger.
- Terminal: point at the VR keyboard and pull the trigger. The keyboard is enlarged for the Frame.

If the game stutters, lower `CameraResolution` in `BepInEx/config/io.daxcess.lcvr.cfg` (for example to 0.7).

## What's different from a normal LCVR install, and why

1. **No FixPluginTypesSerialization.** It hangs the game under FEX. Instead, LCVR's DLLs are listed in `Lethal Company_Data/ScriptingAssemblies.json`, so Unity loads them itself and deserializes LCVR's components without FPTS. LCVR lives in `BepInEx/LCVR-unity/`, not `plugins/`: a second copy in `plugins/` would make LCVR disable itself.
2. **No Harmony patches on Unity native (internal call) methods.** Detours on those overflow the stack under FEX, and the game crashes when the main menu loads. `LCVRLoader` starts LCVR but skips its `CursorPatches` and `CameraPatches`. It redoes the camera fix with an IL transpiler on `Terminal.Update` plus a per-frame check.
3. **Ghost/elevator fix.** If a dead player's spectator ghost is on a moving platform (the mine elevator) when the ship leaves, the moon unloads with the player still attached, and LCVR then floods the log with NullReferenceExceptions. The loader switches the moon's platforms off when the ship leaves.
4. The terminal keyboard is 1.4× bigger and 12 cm closer.

## Building

```bash
./build.sh        # needs podman or docker and the game installed (its DLLs are referenced, never shipped)
./release.sh      # maintainer: build and publish a GitHub release
```

## Upstream

The aim is to get these fixes into LCVR itself. Ready-to-post issue text: [docs/LCVR-ISSUE.md](docs/LCVR-ISSUE.md). Background: [docs/UPSTREAM.md](docs/UPSTREAM.md).

## Licence

MIT for this repo's code. LCVR is GPL-3.0 and BepInEx is LGPL-2.1; they are downloaded from Thunderstore, not redistributed here.

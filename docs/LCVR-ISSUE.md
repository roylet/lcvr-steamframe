# Issue text for DaXcess/LCVR

Ready to paste at https://github.com/DaXcess/LCVR/issues/new. More background is in [UPSTREAM.md](UPSTREAM.md).

---

**Title:** Steam Frame (ARM / FEX): native-method Harmony patches crash and FixPluginTypesSerialization hangs (working workaround inside)

**Body:**

Hi! I got LCVR running on the Steam Frame and would like to get the fixes into LCVR itself, if you're interested.

**Setup**
- Steam Frame (SteamOS, aarch64). Lethal Company runs under Proton + FEX (x86-64 emulation on ARM).
- LCVR 1.5.0, BepInExPack 5.4.2305, no other mods.

**Problems**
1. **FixPluginTypesSerialization hangs** at startup under FEX, so the game never gets past loading.
   *Workaround:* I left FPTS out and added `LCVR.dll` and `Unity.XR.Interaction.Toolkit.dll` to `Lethal Company_Data/ScriptingAssemblies.json` (type 16), so Unity loads them itself and deserializes LCVR's components. LCVR then lives outside `BepInEx/plugins` (otherwise BepInEx loads a second copy and LCVR disables itself), and a small BepInEx plugin starts `LCVR.Plugin` from Unity's copy.
2. **Harmony patches on Unity native (icall) methods crash.** `CursorPatches` and `CameraPatches` overflow the stack when the main menu loads; MonoMod's native detours recurse under FEX.
   *Workaround:* I skipped those two patch classes and did the camera fix without patching native methods: an IL transpiler on `Terminal.Update` that routes `gameplayCamera.targetTexture` sets through a helper, plus a per-frame check that clears `targetTexture` on the active camera while in VR. With this the full game, items, terminal and VR keyboard work.
3. **Possibly not ARM-specific:** if a dead player's spectator ghost is on the mine elevator when the ship leaves, the ghost is parented to the moon's `PlayerPhysicsRegion` (ghost mode sets `isPlayerControlled`). It's destroyed when the moon unloads, `VRHUD.LateUpdate` / `OccludeAudio` throw a NullReferenceException every frame, and the round never ends.
   *Workaround:* at `StartOfRound.ShipHasLeft`, I switch off the moon's physics regions and move any remaining player back to `playersContainer`.

**Code:** https://github.com/roylet/lcvr-steamframe (all fixes are in `loader/Loader.cs`; `install.sh` shows the file layout).

**Proposal:** would you accept a PR with:
- an opt-in config option (or auto-detection when running under FEX) that skips the native-method patches and uses the managed camera fix instead;
- the ghost/elevator fix for (3);
- optionally, LCVR's preload patcher adding the `ScriptingAssemblies.json` entries itself as an alternative to FPTS (they take effect on the next launch)?

Happy to do the work and test on the Frame. Thanks for LCVR!

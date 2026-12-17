using System; using System.Collections.Generic; using System.IO; using System.Linq; using System.Reflection;
using BepInEx; using BepInEx.Bootstrap; using HarmonyLib; using UnityEngine; using UnityEngine.Rendering; using UnityEngine.SceneManagement;

// Steam Frame (ARM, x86 emulated by FEX) workarounds for LCVR.
//  1. FixPluginTypesSerialization hangs under FEX. Instead Unity itself loads LCVR.dll (listed in
//     Lethal Company_Data/ScriptingAssemblies.json), and this stub starts LCVR.Plugin from Unity's copy.
//     If a game update reset that file, the entries are put back here and VR works from the next launch.
//  2. Harmony patches on Unity *native* (icall) methods need native detours, which recurse until the
//     stack overflows under FEX. LCVR's CursorPatches and CameraPatches are skipped; the camera one
//     (keep the player camera rendering to the headset) is re-done here without patching natives.
//  3. Terminal.Update's gameplayCamera.targetTexture sets are rewritten (IL transpiler) so the VR camera never
//     renders into a texture; clearing it afterwards instead stopped world-space UI (terminal text, VR keyboard)
//     from drawing.
//  4. LCVR's dead-player ghost mode sets isPlayerControlled, so the game parents the ghost to moving platforms
//     (mine elevator). If it is still on one when the moon unloads, the player and VR camera are destroyed with it.
//     At ShipHasLeft (2 s before the unload) the moon's platforms are switched off; 1 s later stragglers are moved.
//  5. LCVR's terminal keyboard is enlarged 1.4x and moved 12 cm closer (hard to read on the Frame).
[BepInPlugin("frame.lcvrloader", "LCVR Loader (Frame)", "1.6.0")]
public class LCVRLoader : BaseUnityPlugin {
  static readonly HashSet<string> SkipPatchClasses = new HashSet<string> { "LCVR.Patches.CursorPatches", "LCVR.Patches.CameraPatches" };
  static readonly string[] UnityLoadedAssemblies = { "../../BepInEx/LCVR-unity/LCVR.dll", "../../BepInEx/LCVR-unity/deps/Unity.XR.Interaction.Toolkit.dll" };
  const int UserAssemblyType = 16;
  static readonly BepInEx.Logging.ManualLogSource Log = BepInEx.Logging.Logger.CreateLogSource("LCVR Loader (Frame)");
  static FieldInfo containerTypeField;
  static Func<bool> inVR = () => false;
  static LCVRLoader instance;

  void Awake() {
    instance = this;
    var asm = AppDomain.CurrentDomain.GetAssemblies().FirstOrDefault(a => a.GetName().Name == "LCVR");
    if (asm == null) {
      Log.LogError("LCVR assembly was not loaded by Unity (ScriptingAssemblies.json was probably reset by a game update)");
      RepairScriptingAssemblies();
      return;
    }

    containerTypeField = AccessTools.Field(typeof(PatchClassProcessor), "containerType");
    new Harmony("frame.lcvrloader").Patch(AccessTools.Method(typeof(PatchClassProcessor), nameof(PatchClassProcessor.Patch)),
      prefix: new HarmonyMethod(typeof(LCVRLoader), nameof(SkipNativePatches)));

    var inVrProp = asm.GetType("LCVR.Managers.VRSession")?.GetProperty("InVR", BindingFlags.Public | BindingFlags.Static);
    if (inVrProp != null) inVR = () => { try { return (bool)inVrProp.GetValue(null); } catch { return false; } };
    else Log.LogWarning("LCVR.Managers.VRSession.InVR not found; camera fix always on");

    Log.LogInfo("Starting LCVR from " + asm.Location);
    Chainloader.ManagerObject.AddComponent(asm.GetType("LCVR.Plugin", true));
    RenderPipelineManager.beginContextRendering += (ctx, cams) => FixCameras();

    var h2 = new Harmony("frame.lcvrloader.terminal");
    h2.Patch(AccessTools.Method(typeof(Terminal), "Update"), transpiler: new HarmonyMethod(typeof(LCVRLoader), nameof(RedirectTargetTexture)));
    h2.Patch(AccessTools.Method(typeof(Terminal), nameof(Terminal.BeginUsingTerminal)), postfix: new HarmonyMethod(typeof(LCVRLoader), nameof(OnBeginTerminal)));
    new Harmony("frame.lcvrloader.unload").Patch(AccessTools.Method(typeof(StartOfRound), nameof(StartOfRound.ShipHasLeft)),
      prefix: new HarmonyMethod(typeof(LCVRLoader), nameof(OnShipHasLeft)));
  }

#pragma warning disable 0649
  [Serializable] class ScriptingAssemblies { public List<string> names; public List<int> types; }
#pragma warning restore 0649

  // Re-adds LCVR to Lethal Company_Data/ScriptingAssemblies.json so Unity loads it on the next launch.
  static void RepairScriptingAssemblies() {
    try {
      var path = Path.Combine(Application.dataPath, "ScriptingAssemblies.json");
      if (!File.Exists(Path.Combine(Paths.BepInExRootPath, "LCVR-unity", "LCVR.dll"))) { Log.LogError("BepInEx/LCVR-unity/LCVR.dll is missing; run the installer again"); return; }
      var data = JsonUtility.FromJson<ScriptingAssemblies>(File.ReadAllText(path));
      if (data?.names == null || data.types == null || data.names.Count != data.types.Count) { Log.LogError("Unexpected ScriptingAssemblies.json format; run the installer again"); return; }
      int added = 0;
      foreach (var name in UnityLoadedAssemblies) {
        if (data.names.Contains(name)) continue;
        data.names.Add(name); data.types.Add(UserAssemblyType); added++;
      }
      if (added == 0) { Log.LogError("ScriptingAssemblies.json already lists LCVR, but Unity did not load it"); return; }
      File.Copy(path, path + ".lcvr-backup", true);
      File.WriteAllText(path, JsonUtility.ToJson(data));
      Log.LogWarning("Re-added LCVR to ScriptingAssemblies.json. Restart the game to play in VR.");
    } catch (Exception e) { Log.LogError("Could not repair ScriptingAssemblies.json: " + e); }
  }

  static bool SkipNativePatches(PatchClassProcessor __instance, ref List<MethodInfo> __result) {
    var t = containerTypeField?.GetValue(__instance) as Type;
    if (t == null || !SkipPatchClasses.Contains(t.FullName)) return true;
    Log.LogInfo("Skipping " + t.FullName + " (native-method patch, crashes under FEX)");
    __result = new List<MethodInfo>();
    return false;
  }

  void LateUpdate() => FixCameras();

  static void OnShipHasLeft() {
    try {
      var round = StartOfRound.Instance;
      int off = 0;
      foreach (var region in FindObjectsOfType<PlayerPhysicsRegion>()) {
        if (region.gameObject.scene == round.gameObject.scene) continue; // ship, or a vehicle attached to it
        region.disablePhysicsRegion = true;
        round.CurrentPlayerPhysicsRegions.Remove(region);
        off++;
      }
      Log.LogInfo("Ship left: switched off " + off + " moon platform(s)");
      // The game's own LateUpdate now moves the player back to playersContainer. Check that before the unload.
      if (instance != null) instance.StartCoroutine(RescuePlayers());
    } catch (Exception e) { Log.LogError("Platform detach failed: " + e); }
  }

  static System.Collections.IEnumerator RescuePlayers() {
    yield return new WaitForSeconds(1f);
    var round = StartOfRound.Instance;
    if (round == null) yield break;
    foreach (var p in round.allPlayerScripts) {
      if (p == null || p.gameObject.scene == round.gameObject.scene) continue;
      Log.LogWarning("Moving " + p.name + " off " + (p.transform.parent ? p.transform.parent.name : "the moon scene") + " before unload");
      p.physicsParent = null; p.overridePhysicsParent = null; p.lastSyncedPhysicsParent = null;
      p.transform.SetParent(round.playersContainer);
    }
  }

  static bool keyboardEnlarged;
  static void OnBeginTerminal(Terminal __instance) {
    if (inVR()) EnlargeTerminalKeyboard(__instance);
  }

  // LCVR's terminal keyboard is small and hard to read on the Frame: make it 40% bigger and bring it 12 cm closer.
  static void EnlargeTerminalKeyboard(Terminal terminal) {
    try {
      var kb = terminal.transform.parent?.parent?.Find("NonNativeKeyboard(Clone)");
      if (kb == null || keyboardEnlarged) return;
      keyboardEnlarged = true;
      kb.localScale *= 1.4f;
      var player = GameNetworkManager.Instance.localPlayerController.transform.position;
      var dir = player - kb.position; dir.y = 0;
      if (dir.sqrMagnitude > 0.0001f) kb.position += dir.normalized * 0.12f;
      Log.LogInfo("Terminal keyboard enlarged, now at " + kb.position);
    } catch (Exception e) { Log.LogWarning("Keyboard enlarge failed: " + e.Message); }
  }

  // Terminal.Update sets gameplayCamera.targetTexture every frame. Route those calls through SetTargetTexture,
  // which (like LCVR's CameraPatches) never lets the active camera render into a texture in VR.
  static IEnumerable<CodeInstruction> RedirectTargetTexture(IEnumerable<CodeInstruction> code) {
    var setter = AccessTools.PropertySetter(typeof(Camera), nameof(Camera.targetTexture));
    var mine = AccessTools.Method(typeof(LCVRLoader), nameof(SetTargetTexture));
    int n = 0;
    foreach (var ci in code) {
      if ((ci.opcode == System.Reflection.Emit.OpCodes.Callvirt || ci.opcode == System.Reflection.Emit.OpCodes.Call) && ci.operand as MethodInfo == setter) {
        n++; ci.opcode = System.Reflection.Emit.OpCodes.Call; ci.operand = mine;
      }
      yield return ci;
    }
    Log.LogInfo("Terminal.Update: redirected " + n + " targetTexture sets");
  }

  public static void SetTargetTexture(Camera cam, RenderTexture rt) {
    if (rt != null && inVR() && StartOfRound.Instance != null && StartOfRound.Instance.activeCamera == cam) rt = null;
    if (cam.targetTexture != rt) cam.targetTexture = rt;
  }

  // Replacement for LCVR's CameraPatches: the game must not redirect the player camera into a RenderTexture in VR.
  static void FixCameras() {
    try {
      if (!inVR()) return;
      var scene = SceneManager.GetActiveScene().name;
      if (scene == "ColdOpen1" || scene == "ColdOpen2") {
        foreach (var c in Camera.allCameras) if (c.targetTexture != null) c.targetTexture = null;
        return;
      }
      var cam = StartOfRound.Instance != null ? StartOfRound.Instance.activeCamera : null;
      if (cam != null && cam.targetTexture != null) cam.targetTexture = null;
    } catch { }
  }
}

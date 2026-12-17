#!/usr/bin/env bash
# Lethal Company VR (LCVR) for the Steam Frame: installer.
#   ./install.sh               install or update (BepInEx + LCVR + Frame loader)
#   ./install.sh repair        re-patch ScriptingAssemblies.json after a game update / "Verify files"
#   ./install.sh status        show what is installed
#   ./install.sh uninstall     remove VR only (keeps BepInEx and other mods)
#   ./install.sh uninstall --all   also remove BepInEx
# Options: --game-dir DIR (default: found through Steam's library folders)
# Only files inside the game folder are changed. Nothing needs root.
set -euo pipefail

VERSION=1.6.0
REPO=roylet/lcvr-steamframe
BEPINEX_URL=https://thunderstore.io/package/download/BepInEx/BepInExPack/5.4.2305/
BEPINEX_SHA=f99b6302b6bdca5bab26f275c261cca448b29bbac34eaa5cbebb42c4246fb244
LCVR_URL=https://thunderstore.io/package/download/DaXcess/LethalCompanyVR/1.5.0/
LCVR_SHA=9c2b4ee636021450ddc341739535300f6ef1a44e79c1d27711983f711af8b5b9
LOADER_URL=https://github.com/$REPO/releases/download/v$VERSION/LCVRLoader.dll
LOADER_SHA=@LOADER_SHA@   # filled in by release.sh
APPID=1966720
LAUNCH_OPTION='WINEDLLOVERRIDES="winhttp=n,b" %command%'
STATE="${XDG_STATE_HOME:-$HOME/.local/state}/lcvr-steamframe"
ENTRIES=('../../BepInEx/LCVR-unity/LCVR.dll' '../../BepInEx/LCVR-unity/deps/Unity.XR.Interaction.Toolkit.dll')

say()  { printf '\033[1m==>\033[0m %s\n' "$*"; }
warn() { printf '\033[33mWarning:\033[0m %s\n' "$*" >&2; }
die()  { printf '\033[31mError:\033[0m %s\n' "$*" >&2; exit 1; }

CMD=install GAME=""; ALL=0
while [ $# -gt 0 ]; do
  case "$1" in
    install|repair|status|uninstall) CMD=$1 ;;
    --all) ALL=1 ;;
    --game-dir) GAME=${2:?}; shift ;;
    -h|--help) sed -n '2,10p' "$0" | sed 's/^# \{0,1\}//'; exit 0 ;;
    *) die "unknown argument: $1 (see --help)" ;;
  esac; shift
done

for t in curl unzip python3 sha256sum; do command -v $t >/dev/null || die "$t is needed"; done

find_game() {
  local libs=("$HOME/.local/share/Steam" "$HOME/.steam/steam")
  local vdf
  for vdf in "$HOME/.local/share/Steam/steamapps/libraryfolders.vdf" "$HOME/.steam/steam/steamapps/libraryfolders.vdf"; do
    [ -f "$vdf" ] && while IFS= read -r p; do libs+=("$p"); done < <(sed -n 's/^[[:space:]]*"path"[[:space:]]*"\(.*\)"/\1/p' "$vdf")
  done
  local l
  for l in "${libs[@]}"; do
    if [ -f "$l/steamapps/appmanifest_$APPID.acf" ] && [ -d "$l/steamapps/common/Lethal Company" ]; then
      echo "$l/steamapps/common/Lethal Company"; return 0
    fi
  done
  return 1
}

[ -n "$GAME" ] || GAME=$(find_game) || die "Lethal Company not found. Install it in Steam first, or pass --game-dir."
DATA="$GAME/Lethal Company_Data"; JSON="$DATA/ScriptingAssemblies.json"; BX="$GAME/BepInEx"
[ -f "$JSON" ] || die "$GAME does not look like a Lethal Company install (no ScriptingAssemblies.json)"

game_running() { pgrep -f 'Lethal Company\.exe' >/dev/null 2>&1; }

# Adds (add) or removes (remove) LCVR's entries in ScriptingAssemblies.json. Prints what it did.
patch_json() {
  python3 -I - "$1" "$JSON" "${ENTRIES[@]}" <<'PY'
import json, sys
mode, path, entries = sys.argv[1], sys.argv[2], sys.argv[3:]
d = json.load(open(path))
names, types = d["names"], d["types"]
assert len(names) == len(types), "names/types length mismatch"
changed = 0
for e in entries:
    if mode == "add" and e not in names:
        names.append(e); types.append(16); changed += 1
    elif mode == "remove" and e in names:
        i = names.index(e); del names[i]; del types[i]; changed += 1
if changed:
    open(path, "w").write(json.dumps(d, separators=(",", ":")))
print(changed)
PY
}

json_ok() { python3 -I -c 'import json,sys; n=json.load(open(sys.argv[1]))["names"]; sys.exit(0 if all(e in n for e in sys.argv[2:]) else 1)' "$JSON" "${ENTRIES[@]}"; }

fetch() { # url sha out
  curl -fsSL --retry 3 -o "$3" "$1" || die "download failed: $1"
  echo "$2  $3" | sha256sum -c --quiet - || die "checksum mismatch for $1"
}

backup() {
  mkdir -p "$STATE"
  local f="$STATE/backup-$(date +%Y%m%d-%H%M%S).tar.gz" items=()
  local i; for i in BepInEx winhttp.dll doorstop_config.ini .doorstop_version "Lethal Company_Data/ScriptingAssemblies.json"; do
    [ -e "$GAME/$i" ] && items+=("$i")
  done
  tar -C "$GAME" --exclude='BepInEx/*.log' --exclude='BepInEx/cache' -czf "$f" "${items[@]}"
  [ -f "$STATE/ScriptingAssemblies.json.orig" ] || { json_ok || cp "$JSON" "$STATE/ScriptingAssemblies.json.orig"; }
  say "Backup: $f"
}

do_install() {
  game_running && die "Quit Lethal Company first."
  [ "$(uname -m)" = aarch64 ] || warn "This is for the Steam Frame (ARM). On an x86 PC, install LCVR normally with a mod manager."
  local here; here=$(cd "$(dirname "$0")" && pwd)
  T=$(mktemp -d); trap 'rm -rf "$T"' EXIT
  say "Downloading BepInExPack 5.4.2305 and LCVR 1.5.0 from Thunderstore"
  fetch "$BEPINEX_URL" "$BEPINEX_SHA" "$T/bepinex.zip"
  fetch "$LCVR_URL" "$LCVR_SHA" "$T/lcvr.zip"
  if [ -f "$here/LCVRLoader.dll" ]; then cp "$here/LCVRLoader.dll" "$T/"
  elif [ -f "$here/dist/LCVRLoader.dll" ]; then cp "$here/dist/LCVRLoader.dll" "$T/"
  else
    case "$LOADER_SHA" in @*) die "no LCVRLoader.dll next to this script and no release checksum set" ;; esac
    say "Downloading LCVRLoader $VERSION"; fetch "$LOADER_URL" "$LOADER_SHA" "$T/LCVRLoader.dll"
  fi
  unzip -q "$T/bepinex.zip" -d "$T/bx"; unzip -q "$T/lcvr.zip" -d "$T/lcvr"

  backup

  say "Installing BepInEx into $GAME"
  # Keep the user's BepInEx.cfg if there is one (the pack's copy only holds defaults).
  [ -f "$BX/config/BepInEx.cfg" ] && rm "$T/bx/BepInExPack/BepInEx/config/BepInEx.cfg"
  cp -r "$T/bx/BepInExPack/." "$GAME/"

  say "Installing LCVR (loaded by Unity, not by BepInEx's plugin folder)"
  local L="$T/lcvr/BepInEx/plugins/LCVR"
  rm -rf "$BX/LCVR-unity" "$BX/plugins/LCVR"        # plugins/LCVR would load a 2nd copy and disable VR
  mkdir -p "$BX/LCVR-unity/deps" "$BX/LCVR-unity/RuntimeDeps" "$BX/patchers/LCVR" "$BX/plugins/LCVRLoader"
  cp "$L/LCVR.dll" "$L/LCVR.dll.sig" "$L/lethalcompanyvr" "$L/lethalcompanyvr-levels" "$BX/LCVR-unity/"
  cp "$L/RuntimeDeps/"*.dll "$BX/LCVR-unity/deps/"
  cp "$T/lcvr/BepInEx/patchers/LCVR/"* "$BX/patchers/LCVR/"
  cp "$T/LCVRLoader.dll" "$BX/plugins/LCVRLoader/"

  # FixPluginTypesSerialization hangs the game under FEX: park it if present.
  local fpts
  for fpts in "$BX/patchers/FixPluginTypesSerialization" "$BX/patchers/Hamunii-FixPluginTypesSerialization"; do
    if [ -d "$fpts" ]; then mkdir -p "$STATE/disabled"; rm -rf "$STATE/disabled/$(basename "$fpts")"; mv "$fpts" "$STATE/disabled/"; warn "Moved $(basename "$fpts") to $STATE/disabled (it hangs on the Frame)"; fi
  done

  say "Patching ScriptingAssemblies.json (added $(patch_json add) entries)"
  json_ok || die "ScriptingAssemblies.json patch did not stick"

  cat <<EOF

$(say "Done.")
One manual step (once): in Steam, open Lethal Company > Properties > General > Launch options and set:

    $LAUNCH_OPTION

Then start the game from SteamVR. To play flat with mods, add --disable-vr before %command%.
After a game update or "Verify files", VR repairs itself: just start the game twice
(or run: $0 repair).
EOF
}

do_repair() {
  game_running && die "Quit Lethal Company first."
  [ -f "$BX/LCVR-unity/LCVR.dll" ] || die "LCVR is not installed; run $0 install"
  say "Added $(patch_json add) missing entries to ScriptingAssemblies.json"
}

do_status() {
  echo "Game:     $GAME"
  [ -f "$BX/core/BepInEx.dll" ] && echo "BepInEx:  installed" || echo "BepInEx:  missing"
  [ -f "$BX/LCVR-unity/LCVR.dll" ] && echo "LCVR:     installed" || echo "LCVR:     missing"
  [ -f "$BX/plugins/LCVRLoader/LCVRLoader.dll" ] && echo "Loader:   installed" || echo "Loader:   missing"
  json_ok && echo "Unity entries: present" || echo "Unity entries: MISSING (run: $0 repair)"
  [ -d "$BX/plugins/LCVR" ] && warn "BepInEx/plugins/LCVR exists: remove it, it disables VR"
  [ -d "$BX/patchers/FixPluginTypesSerialization" ] && warn "FixPluginTypesSerialization is installed: it hangs on the Frame"
  return 0
}

do_uninstall() {
  game_running && die "Quit Lethal Company first."
  backup
  say "Removed $(patch_json remove) entries from ScriptingAssemblies.json"
  rm -rf "$BX/LCVR-unity" "$BX/plugins/LCVRLoader" "$BX/patchers/LCVR"
  if [ $ALL = 1 ]; then
    rm -rf "$BX" "$GAME/winhttp.dll" "$GAME/doorstop_config.ini" "$GAME/.doorstop_version"
    say "BepInEx removed. Also clear the game's launch options in Steam."
  fi
  say "Done."
}

do_$CMD

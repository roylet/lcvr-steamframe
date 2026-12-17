# Planned: native Steam Frame controller support

**Goal:** the game sees the Frame controllers as Frame controllers, not as Oculus Touch, so every button (bumpers, d-pad, view, A/B/X/Y, thumbrest) can be bound in LCVR.

## What we know (2026-12-18)

- LCVR only offers Unity OpenXR's built-in profiles (Oculus Touch, Index, Vive, WMR, HP Reverb G2, Quest Pro/Plus, KHR simple). SteamVR therefore emulates a Touch controller (`frame_controller_remapping.json`, priority 95), and the Frame-only buttons are lost.
- SteamVR's OpenXR runtime (`/opt/steamvr/bin/linuxarm64/vrclient.so`, SteamVR/OpenXR 2.19.5) has a native profile:
  - interaction profile `/interaction_profiles/valve/frame_controller` (there is also a `frame_controller_valve` variant)
  - extension `XR_VALVE_frame_controller_interaction`
- SteamVR's driver profile (`/opt/steamvr/drivers/frame_controller/resources/input/frame_controller_profile.json`) lists these inputs: system, menu, view, a, b, x, y, dpad_up/right/down/left, bumper, trigger, grip, thumbstick, thumbrest, plus the grip/aim poses and haptics. Its mirror mappings suggest the **left** controller has the d-pad and view button and the **right** has A/B/X/Y and menu, like a gamepad split in two. Both have a bumper.
- Component paths seen in the runtime include `.../bumper/click|touch`, `.../dpad_*/click|touch`, `.../view/click|touch`, `.../thumbrest/touch`, `.../a|b|x|y/click|touch`. The exact path list for each hand still needs confirming.

## Plan

1. **Confirm the paths.** Write a tiny OpenXR test that suggests bindings for `/interaction_profiles/valve/frame_controller` and logs which ones the runtime accepts (`xrSuggestInteractionProfileBindings` rejects invalid paths). Alternatively, the extension spec may be published by then.
2. **Add a Unity OpenXR interaction feature** in the loader: an `OpenXRInteractionFeature` subclass, modelled on Unity's `ValveIndexControllerProfile` source. It requests `XR_VALVE_frame_controller_interaction`, registers a `FrameController` Input System layout with usages (PrimaryButton, SecondaryButton, Trigger, Grip, Primary2DAxis…), and gets added to `OpenXRSettings.Instance.features` before LCVR starts XR.
3. **Bindings.** Check whether LCVR's input actions use generic usages (`<XRController>{PrimaryButton}`) or device-specific paths. Then add Frame defaults (the bumpers and d-pad give spare buttons, e.g. for sprint, emotes, item slots), set through LCVR's `ControllerBindingsOverride` or a shipped bindings file.
4. **Test in the headset**, then offer it upstream to LCVR as a separate PR from the FEX workarounds.

## Fallback without code

SteamVR's controller binding screen for Lethal Company can remap Frame buttons onto Touch inputs. Only a few extra buttons are possible that way.

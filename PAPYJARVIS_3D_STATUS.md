# PapyJarvis 3D Avatar — Working Status

> **Restoration note:** The previous `PAPYJARVIS_3D_STATUS.md` could not be recovered from the current checkout or available Git history. This file is a reconstruction from the implementation currently present in the repository; it is not a verbatim copy of the missing notes. Any original task-specific requirements or pending decisions still need to be supplied.

## Current implementation

- The HUD has two selectable display styles: **Arc Reactor** and **PapyJarvis**. The selector is in `lib/screens/settings/papyjarvis_settings_screen.dart`; style state is handled by `SettingsService` and consumed by `lib/widgets/papyjarvis_hud_widget.dart`.
- The PapyJarvis style now hosts a procedural three.js bust in a transparent Android WebView. The model includes a red helmet, curved gold faceplate and jaw, luminous eye slits, shoulders/chest armor, Arc Reactor, directional lighting, wireframe echo, and particles.
- The WebView sends its `ready` message over the local `PapyAvatar` JavaScript interface. Flutter can then bridge phase, theme color, and drag tilt via the per-view method channel. Calls made before the JavaScript scene is ready are queued.
- Phases supported by the scene: `idle`, `listening`, `thinking`, `executing`, and `speaking`; motion, eye glow, reactor intensity, and jaw envelope interpolate with phase changes.
- Non-Android platforms retain the bundled portrait fallback. The standalone HTML preview cycles phases and responds to pointer drag when opened in a browser.
- The camera constants are shared in `assets/avatar/papyjarvis_avatar.js`; `getReactorScreenFraction` and the Node test validate the projected chest location for aligning Flutter overlays.

## Relevant files

- `assets/avatar/papyjarvis_avatar.js` — procedural scene, phase animation, and `PJ` bridge API.
- `assets/avatar/three.global.js` — vendored three.js 0.160.0 ES-module source bundled as a browser global / CommonJS export, avoiding the deprecated legacy UMD build.
- `assets/avatar/index.html` — standalone live preview / WebView page.
- `lib/widgets/papyjarvis_three_avatar.dart` — AndroidView host and Dart-to-JavaScript calls.
- `android/app/src/main/kotlin/com/papyjarvis/papyjarvis/PapyAvatarPlatformView.kt` — local WebView and JavaScript bridge.
- `lib/widgets/papyjarvis_hud_widget.dart` — selects and positions the 3D avatar in the HUD.
- `tool/test_avatar_frame.js` — Node smoke and camera-frame test.

## Verification / open items

- `node --check assets/avatar/three.global.js`, `node --check assets/avatar/papyjarvis_avatar.js`, `node tool/test_avatar_frame.js`, and `git diff --check` pass without warnings.
- Flutter/Dart SDK is not installed in this sandbox, so Flutter analysis/build and Android device rendering have not been verified. Validate `AndroidView`, Kotlin platform registration, WebGL transparency, and stage framing on device when the Flutter toolchain is available.
- Original task-specific acceptance criteria were not recoverable with the missing status file; this is a best-effort implementation based on the supplied source and bridge contract.

# Contributing

## Source layout

The Lua source is under `Test_C/Binaries/Win64/ue4ss/Mods/GrenadeWheel/Scripts/`.

| File | Purpose |
| --- | --- |
| `main.lua` | Handles grenade controls, inventory lookup, equipment swaps, and the game-thread update. |
| `gameplay_settings.lua` | Adds the native settings section and persists choices. |
| `languages.lua` | Provides text for the settings menu and weapon wheel, with English as the fallback. |
| `weapon_wheel.lua` | Adds individual and grouped grenade entries to the native wheel and manages the optional amber highlight. |
| `trajectory_preview.lua` | Prepares the preview and first contact. |
| `amber_pass.lua` | Displays the adaptive arc with the PAK in `Test_C/Content/Paks/~mods/`. |
| `trajectory_world.lua` | Provides the fallback preview. |
| `grenade_physics.lua` | Applies the experimental bounce and sliding settings. |

`tools/material/` contains the shader (`amber.hlsl`) and the Unreal Engine 5.6 script that builds the material in the PAK. The parameter names and point count must match `amber_pass.lua`.

The empty `enabled.txt` at the root of the mod enables it in UE4SS. Keep comments focused on the game assumptions, reflected fields, and event ordering that are necessary to maintain the code.

## Testing

Test changes in a separate game installation or test copy. Cover the following areas when they are affected.

- **Controls and inventory** — both scroll directions, remapped grenade keys, transfers between containers, and both after-throw options.
- **Weapon wheel** — one entry per available type, quantity updates after throws and inventory transfers, regrouping and submenu selection, and restoring the stock highlight when the amber option is off.
- **Settings and trajectory** — slider defaults, restoration at 100%, persistence, daylight and night visibility, both throw styles, and the first-impact marker. Check the preview in motion as well as with steady aim.

Record the game version shown in the game and the test platform in the README. Use the README for installation and player controls.

## Release preparation

Update the changelog under **Unreleased** as user-facing changes are made. Keep screenshots in `docs/images/` with relative links in the README. Keep player preferences, saves, logs, credentials, and personal information out of source changes and release archives.

Prepare and verify the source and installation ZIP locally. Keep `Mods/GrenadeWheel/settings.ini` out of the package so it preserves each player's choices. The bundled UE4SS files include the upstream license.

Wait for the maintainer's explicit approval before creating a version commit. With approval, move the verified changelog entries to the dated version heading and check Git author and committer metadata. Use that changelog section for the release notes and attach the ZIP built from the same version when publishing a release.

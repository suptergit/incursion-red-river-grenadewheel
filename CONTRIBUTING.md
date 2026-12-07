# Contributing

The Lua source is under `Test_C/Binaries/Win64/ue4ss/Mods/GrenadeWheel/Scripts/`. `main.lua` handles equipment and input, `gameplay_settings.lua` handles the menu and persistence, `weapon_wheel.lua` adds grenade entries to the native attachment wheel, and `languages.lua` contains translations. Follow the surrounding Lua style and use comments to explain engine dependencies and sequencing.

Test changes in a separate game installation or test copy. For gameplay changes, cover mouse-wheel direction, a rebound grenade key, inventory updates and both after-throw options. For weapon-wheel changes, also cover deduplication, regrouping as stock changes and drawing from the submenu. Record the game version and test platform when updating the compatibility information in the README.

Describe user-facing changes under **Unreleased** in the changelog. Keep setup and control instructions in the README. Keep local preferences, saves, logs, credentials and personal information out of source changes and release archives. Review Git author and committer metadata before publishing.

Keep new versions local until the maintainer explicitly approves a version commit. After approval, move the corresponding changelog entries to the version heading.

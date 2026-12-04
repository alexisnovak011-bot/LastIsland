# Mobile controls and camera update

This update modifies the existing Godot project in place; it does not replace the project architecture or remove gameplay systems.

## Changes
- Reorganized the mobile HUD into a compact combat layout: fire, aim, jump, melee, interact, crouch, sprint, camera, and a utility menu.
- Moved crafting, food, repair, save, and load actions into the utility menu to reduce screen clutter.
- Added hold-to-fire behavior on the fire button; the existing weapon cooldown still controls the actual fire rate.
- Added an aim toggle with a closer shoulder camera and narrower field of view.
- Replaced the fixed third-person camera position with a SpringArm3D camera arm that can retract against obstacles.
- Smoothed camera pitch, player yaw response, camera zoom, and shoulder offset.
- Kept the existing first-person toggle and reset aim state when entering first person.
- Used `InputEventScreenDrag.screen_relative` for touch-look deltas so sensitivity is less dependent on viewport stretch scaling.
- Preserved existing world, combat, crafting, save/load, resource, and zombie systems.

## Validation status
- Archive integrity and edited file presence checked after packaging.
- Godot 4 editor/runtime is not installed in the build environment, so GDScript parsing, gameplay execution, Android touch behavior, and Android export are **not yet verified**.

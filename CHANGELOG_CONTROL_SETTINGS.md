# Control and camera settings update

## Changes in this iteration

- Added a control settings panel to the existing mobile HUD.
- Added separate adjustable look sensitivity and aiming sensitivity sliders.
- Added optional inverted vertical look.
- Saved those settings locally with `ConfigFile` at `user://control_settings.cfg`.
- Enabled aiming sensitivity and zoom FOV in both first-person and third-person camera modes.
- Added clear camera-mode feedback on the camera toggle button.
- Improved the virtual joystick response with a dead zone and a matched movement radius.
- Prevented the global touch-look recognizer from stealing touches that begin inside open utility/settings panels.

## Not yet implemented

- Editable HUD button positions and sizes.
- Gyroscope aiming.
- Full first-person weapon/arm animation and weapon-specific reload animations.
- Multiplayer networking and server authority.
- Online matchmaking, persistence and dedicated server deployment.

## Verification

- Project files and resource paths were retained from the existing HUD/camera update archive.
- ZIP integrity and resource-reference checks should be run after packaging.
- Godot is not installed in the current build environment, so GDScript parsing, editor import, runtime camera behavior and Android device testing are not claimed as passed.

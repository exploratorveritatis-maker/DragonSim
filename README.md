# DragonSim

A dragon rider game for Godot 4.6, flown with the S Pen.

## Scenes

- **scenes/pose_test.tscn**: the PC test scene (the main scene, F5). It has side panels with stand-ins for the pen, keyboard controls and every tuning setting.
- **scenes/mobile.tscn**: the phone layout. It has a pen pad in a bottom corner and a LAYOUT button in the top corner that pauses the game so you can drag the pad somewhere else and resize it. Run this one on the phone; on the phone it reads the real S Pen.
- **scenes/terrain_edit.tscn**: the Terrain3D node. Open it in the editor to sculpt or paint the land. The game loads whatever you save there.

## Folders

- **scripts/**: all game code, commented throughout.
- **tests/**: test tools, not part of the game. rig_selftest.tscn is the full checklist (about 5 minutes); flight_probe.tscn is a quick tool for checking one move at a time.
- **terrain_data/**: the saved land (Terrain3D regions).
- **models/**: the dragon model and its textures.
- **addons/terrain_3d/**: the Terrain3D add-on (version 1.1), with its Android libraries.
- **demo/assets/textures/**: the grass and rock ground textures, from Terrain3D's demo (free CC0 textures from ambientCG). The ground uses them, so don't delete them.

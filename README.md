# DragonSim

A dragon racing and dogfight game for Godot 4.6, flown with touch sticks on a phone.

## Scenes

- **scenes/track_1.tscn**: Track 1, a one-minute race with the phone layout. Start standing on a cliff top, run off the edge (or take off) and dive, fly through the numbered rings in order to the finish. The clock starts when you move; RESTART (top corner) starts over. The course is laid out in scripts/track_land.gd, the race in scripts/race.gd.
- **scenes/sky_test.tscn**: the wind solver's test ground, with boost gates and lift arrows.
- **scenes/trial.tscn**: the plateau, mountains and valley map, with the phone layout (touch sticks, Breath and Glide buttons, a LAYOUT button that pauses the game so you can move the buttons and pick the stick layout).
- **scenes/canyon_leg.tscn**: the canyon leg built from a density field, with the phone layout.
- **scenes/mobile.tscn**: the phone layout over the original test hills.
- **scenes/pose_test.tscn**: the PC test scene (the main scene, F5): the same game with side panels holding every tuning setting. The mouse stands in for a thumb on the sticks.
- **scenes/terrain_edit.tscn**: the Terrain3D node. Open it in the editor to sculpt or paint the land. The game loads whatever you save there.

## Folders

- **scripts/**: all game code, commented throughout. touch_controls.gd is the sticks; pen_controls.gd is the controls state they write into (the name is left over from the S Pen, which the game no longer uses); flight.gd is the flight physics; wind_field.gd is the air.
- **tests/**: test tools, not part of the game. Each writes a report into tests/. controls_test.tscn checks the stick controls; rig_selftest.tscn is the old full checklist.
- **terrain_data/**: the saved land (Terrain3D regions).
- **models/**: the dragon model and its textures.
- **addons/terrain_3d/**: the Terrain3D add-on (version 1.1), with its Android libraries.
- **demo/assets/textures/**: the grass and rock ground textures, from Terrain3D's demo (free CC0 textures from ambientCG). The ground uses them, so don't delete them.

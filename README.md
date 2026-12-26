# Litten kinematics

The body solver, tracker filter and output mappings from [Litten](https://gestures.space), written in WGSL with JSON5 manifests. Litten turns motion tracker readings into a full-body pose. These are the built-in programs that do that work. Litten interprets them on the CPU.

The files match Litten 3.0.1 (rig ABI v3) and need that version or later.

## Plugins

Each folder in `plugins/` holds a `manifest.json5` and a `plugin.wgsl`.

| Folder | What it does |
| :--- | :--- |
| [`filter`](plugins/filter) | Smooths tracker rotations before the solve. Off by default. |
| [`skeleton`](plugins/skeleton) | Solves the spine, arms and legs, then foot contact, root placement and wrist reach. |
| [`digits`](plugins/digits) | Fills in finger and toe joints that have no tracker. |
| [`steam_vr`](plugins/steam_vr) | Places virtual trackers for SteamVR. |
| [`vrchat_osc`](plugins/vrchat_osc) | Maps body points for VRChat OSC. |
| [`vmc`](plugins/vmc) | Maps the humanoid avatar and trackers for VMC receivers. |
| [`demo_ribbon`](plugins/demo_ribbon) | Spring Ribbon, an example extension with a three-segment ribbon on the upper back. |

## SDK

`sdk/` holds the WGSL helpers that the plugins call, such as `pose_set`, `digit_infer` and `output_bind`. Litten adds the right ones to each plugin when it builds it. They are here for reference. You do not need to copy them into a plugin.

Some names appear in both places. `plugins/skeleton/plugin.wgsl` is the solver, and `sdk/skeleton.wgsl` is the set of functions it uses.

## Manifest schema

[`schema/manifest.schema.json`](schema/manifest.schema.json) describes every field of `manifest.json5`, with types, defaults and limits. It is a JSON Schema (draft-07). Use it with a validator that reads JSON5.

Two commented examples show options that the built-in plugins leave out:

- [`extension.json5`](schema/examples/extension.json5) has a rig color, an `int` OSC parameter, button styles and a control that a switch shows or hides.
- [`output.json5`](schema/examples/output.json5) has a `stream` panel with a `preset`.

Some limits apply:

- Do not add a `$schema` line to a manifest. Litten rejects fields it does not know. Set the schema in your validator or editor instead.
- The JSON support in editors such as VS Code and Zed may report false errors on JSON5 syntax. It works with manifests written as plain JSON, which Litten also accepts.
- A schema cannot check every rule, such as unique IDs or names that WGSL reserves. Litten runs the full check when it loads a plugin.

## Try a change

The quickest way is inside [Litten](https://gestures.space/download). Open **Avatar → Rig plugins** and choose the pencil (**Fork to Edit**) on a solver.

To start from this repository on desktop:

1. Copy a folder from `plugins/` to a place you can write to.
2. In `manifest.json5`, change `id` to your own, such as `example.skeleton`. Litten reserves the built-in stage IDs and will not load a copy that still uses one. Change `name` too, to tell your copy apart.
3. In Litten, open **Avatar → Rig plugins → Open folder** and choose your copy.
4. Choose **Use this solver**, **Use this mapping** or **Use this filter**. To go back, choose **Restore default**, or **Turn filtering off** for a filter. An extension such as `demo_ribbon` starts when you open it.

For a first edit, copy the `skeleton` folder and change `NECK_SHARE` in its `plugin.wgsl` from `0.5` to `0.25`. The neck then takes a smaller share of each head turn.

These files do not compile on their own. Litten adds the remaining bindings, constants and data structures when it builds a plugin. Some are fixed for each kind of plugin, such as `OUT_WAIST` and `Motion`. Others come from the manifest.

## Conventions

- Right-handed axes: +X right, +Y forward, +Z up
- Distances in metres and angles in radians, unless a control states another unit
- Unit quaternions stored as `xyzw`, rotating a vector by `q * v * conj(q)`

The [rig plugin guide](https://gestures.space/rig-plugins) covers the manifest format, the plugin roles and the SDK.

## License

Copyright 2026 Gestures Inc.

Licensed under the [Apache License 2.0](LICENSE). The license covers the files in this repository. It does not cover the Litten app, and it does not grant rights to the Litten name or logo.

# Litten kinematics

The source of the plugins built into [Litten](https://gestures.space), which turns motion tracker readings into a full-body pose. They are written in WGSL with JSON5 manifests. Litten interprets them on the CPU.

You can do two things with plugins, both inside the app:

- **Change how Litten works.** Fork a built-in plugin and edit it. You do not need to download this repository or copy any folders.
- **Write your own rig extension.** Add a tail, wings, a ribbon or anything else that moves with the body. [`demo_ribbon`](plugins/demo_ribbon) is a complete example.

The files match Litten 3.0.1 (rig ABI v3) and need that version or later.

## Fork a built-in plugin

1. In [Litten](https://gestures.space/download), open **Avatar → Rig plugins**. The output mappings are under **Stream**.
2. Choose the pencil (**Fork to Edit**) beside the plugin. Litten makes an editable copy with its own ID and opens it in the editor. On desktop, you choose where to save it.
3. Make a change and choose **Save**. For a first edit, fork the main skeleton and change `NECK_SHARE` from `0.5` to `0.25`. The neck then takes a smaller share of each head turn.
4. Choose **Use this solver** or **Use this mapping** to switch to your copy. **Restore default** goes back to the built-in one.

Tracker smoothing is off until you choose **Enable** beside **Tracker filtering**, also under **Avatar → Rig plugins**. Litten then creates an editable filter for you.

## Write a rig extension

An extension runs after the body is solved. It can read trackers, add bones to the 3D view, send VRChat and VMC outputs, and show its own controls.

- **Start from the example.** Under **Avatar → Rig plugins → Example extensions**, install **Spring Ribbon** and fork it. This is the `demo_ribbon` plugin in this repository. It has three linked segments, spring physics, an optional tracker, VRChat and VMC outputs, and controls.
- **Start from a template.** Choose **New plugin** for a small working extension.
- **Read a tracked example.** [`examples/tracked_tail`](examples/tracked_tail) is a two-segment tail with an optional tracker, a VRChat output and several controls. Download the folder and load it with **Open folder**.

The [rig plugin guide](https://gestures.space/rig-plugins) walks through a first plugin. The [plugin reference](docs/reference.md) covers the SDK, manifest fields, limits, error codes and the sandbox.

## What is in this repository

Each folder in `plugins/` holds a `manifest.json5`, which declares the plugin, and a `plugin.wgsl`, which does the work.

| Folder | Kind | What it does |
| :--- | :--- | :--- |
| [`demo_ribbon`](plugins/demo_ribbon) | Example extension | Spring Ribbon, a three-segment ribbon on the upper back. |
| [`skeleton`](plugins/skeleton) | Built-in solver | Solves the spine, arms and legs, then foot contact, root placement and wrist reach. |
| [`digits`](plugins/digits) | Built-in solver | Fills in finger and toe joints that have no tracker. |
| [`filter`](plugins/filter) | Built-in filter | Smooths tracker rotations before the solve. Off by default. |
| [`steam_vr`](plugins/steam_vr) | Built-in mapping | Places virtual trackers for SteamVR. |
| [`vrchat_osc`](plugins/vrchat_osc) | Built-in mapping | Maps body points for VRChat OSC. |
| [`vmc`](plugins/vmc) | Built-in mapping | Maps the humanoid avatar and trackers for VMC receivers. |

`sdk/` holds the WGSL functions that plugins can call, such as `pose_set`, `digit_infer` and `output_bind`. Litten adds them to each plugin for you. Some names appear in both places. `plugins/skeleton/plugin.wgsl` is the solver, and `sdk/skeleton.wgsl` is the set of functions it uses.

The files do not compile outside Litten. It adds the remaining bindings, constants and data structures when it builds a plugin, such as `OUT_WAIST` and `Motion`.

If you would rather work from a folder on desktop, **Open folder** loads one that holds both files. Give a copy of a built-in plugin a new `id` first, because Litten reserves the originals.

## Manifest schema

[`schema/manifest.schema.json`](schema/manifest.schema.json) describes every field of `manifest.json5`, with types, defaults and limits. It is a JSON Schema (draft-07). Use it with a validator that reads JSON5.

Two commented examples show options that the built-in plugins leave out:

- [`extension.json5`](schema/examples/extension.json5) has a rig color, an `int` OSC parameter, button styles and a control that a switch shows or hides.
- [`output.json5`](schema/examples/output.json5) has a `stream` panel with a `preset`.

Some limits apply:

- Do not add a `$schema` line to a manifest. Litten rejects fields it does not know. Set the schema in your validator or editor instead.
- The JSON support in editors such as VS Code and Zed may report false errors on JSON5 syntax. It works with manifests written as plain JSON, which Litten also accepts.
- A schema cannot check every rule, such as unique IDs or names that WGSL reserves. Litten runs the full check when it loads a plugin.

## Conventions

- Right-handed axes: +X right, +Y forward, +Z up
- Distances in metres and angles in radians, unless a control states another unit
- Unit quaternions stored as `xyzw`, rotating a vector by `q * v * conj(q)`

## License

Copyright 2026 Gestures Inc.

Licensed under the [Apache License 2.0](LICENSE). The license covers the files in this repository. It does not cover the Litten app, and it does not grant rights to the Litten name or logo.

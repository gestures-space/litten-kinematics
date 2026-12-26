# Rig plugin reference

The full reference for Litten rig plugins: rig ABI v3, WGSL SDK `3.0.0`, Litten 3.0.1 or later. If you are new to plugins, start with the [rig plugin guide](https://gestures.space/rig-plugins).

- [Plugin kinds](#plugin-kinds)
- [Entry points, state and supported WGSL](#entry-points-state-and-supported-wgsl)
- [How the WGSL SDK is assembled](#how-the-wgsl-sdk-is-assembled)
- [Built-in stages](#built-in-stages)
- [Manifest reference](#manifest-reference)
- [ABI v3 runtime and sandbox](#abi-v3-runtime-and-sandbox)
- [Plugins in `.cborseq` recordings](#plugins-in-cborseq-recordings)
- [Plugin commands](#plugin-commands)

## Plugin kinds

| `kind` | Role | Built-in ID | How many can run, and what happens on a fault |
| :--- | :--- | :--- | :--- |
| `extension` (default) | Add custom trackers, virtual bones, OSC and VMC outputs, and meters | None. `litten.demo_ribbon` is the bundled example | Many at once, in `plugin.id` order. A fault affects only that plugin. |
| `filter` | Smooth calibrated tracker samples before solving | `litten.filter` | One. Off by default. On a fault, measurements pass through unfiltered. |
| `skeleton` | Solve 23 core body bones (`step`) and placement (`place`) | `litten.skeleton` | One fork. On a fault, the built-in solver handles that frame. |
| `digits` | Infer 76 movable finger and toe bones after placement | `litten.digits` | One fork. On a fault, the built-in solver handles that frame. |
| `vrchat_osc` | Map VRChat OSC tracker points and declared avatar parameters | `litten.vrchat_osc` | One fork. On a fault, the built-in VRChat mapping takes over. |
| `steam_vr` | Map SteamVR virtual trackers before OpenVR conversion | `litten.steam_vr` | One fork. On a fault, the built-in SteamVR mapping takes over. |
| `vmc` | Retarget the 55-joint Unity humanoid avatar, devices and extra bones | `litten.vmc` | One fork. On a fault, the built-in VMC mapping takes over. |

## Entry points, state and supported WGSL

### Entry points

- **Frame step (required):** Write `fn step()`. If you need to report an error, write `fn rig_step() -> i32` instead and return `0` on success or a negative number on failure. Declaring both is a compile error (`duplicate_entry_point`).
- **Placement pass (optional, `skeleton` role only):** Write `fn place()` to adjust root placement, foot contact, floor clearance and controller wrist reach through `motion`. It runs after Litten computes forward kinematics. A `skeleton` fork without `place()` uses Litten's built-in placement pass. Reading or writing `motion` inside `step()` or calling `pose_set` inside `place()` fails compilation with `skeleton_phase`.
- **No other callbacks:** There are no separate functions for initialization, parameter changes or resets. Read controls from `params()` inside `step()`. A button reads as `true` for one frame. Check `frame_reset()` and `frame_reset_kind()` to clear state. When `frame_reset()` is false, apply `frame_world_turn()` to any world orientations you store.

### Persistent state (`var<private>`)

State variables can be scalars, vectors, matrices, structs or fixed-length arrays. They start at zero unless you give them a constant initial value. Litten does not clear them on `frame_reset()`. Values stay until your code changes them or the plugin reloads.

Your code cannot declare its own `@group(...)` or `@binding(...)` storage buffers (`user_storage_binding_forbidden`) or use internal names that start with `_litten_` (`internal_abi_access_forbidden`).

### Supported and rejected WGSL features

- **Supported:** `f32`, `i32`, `u32`, `bool`; `vec2`, `vec3`, `vec4` (and aliases `vec2f`..`vec4u`) with swizzles; `f32` matrices (`mat2x2f`..`mat4x4f`); user `struct` types and fixed-length `array<T, N>`; `const`, `let`, `var<function>`, and `var<private>`; control flow (`if`/`else`, `switch`/`case`/`default`, `loop`, `for`, `while`, `break`, `continue`, `return`); non-recursive helper functions; algebraic, geometric, and bit builtins (`abs`, `min`, `max`, `clamp`, `mix`, `step`, `smoothstep`, `saturate`, `floor`, `ceil`, `round`, `trunc`, `fract`, `sign`, `fma`, `sqrt`, `inverseSqrt`, `dot`, `cross`, `length`, `distance`, `normalize`, `faceForward`, `reflect`, `refract`, `radians`, `degrees`, `transpose`, `determinant`, bit counts/reversals/extract/insert, `select`, `all`, `any`, `bitcast`); and transcendentals (`sin`, `cos`, `tan`, `asin`, `acos`, `atan`, `atan2`, hyperbolic variants, `exp`, `exp2`, `log`, `log2`, `pow`). Dynamic array accesses are bounds-checked against static array lengths.
- **Rejected:** `f16` and `f64` scalars, runtime-sized arrays (`array<T>`), pipeline `override` declarations, textures, samplers, binding arrays, `uniform`/`workgroup`/`push_constant` address spaces, atomics, workgroup/storage barriers, subgroups, ray queries, cooperative matrices, screen-space derivatives (`dpdx`, `dpdy`, `fwidth`), `discard`, GPU pipeline attributes (`@compute`, `@vertex`, `@fragment`), shader I/O `@builtin`/`@location` attributes, and recursion. One validation pass reports up to `32` diagnostics, each with a line and column that start at 1.

## How the WGSL SDK is assembled

Before compiling, Litten puts four layers in front of your code. Their contents depend on the plugin's `kind` and `manifest.json5`:

```text
Layer 0: Hidden compiler ABI (raw @binding(0..=7), _litten_*, .rodata)
  + Layer 1: Universal Core SDK (sdk/core.wgsl, version 3.0.0)
  + Layer 2: Role-scoped capability SDK (wgsl_sdk_document(kind))
  + Layer 3: Pure manifest-generated bindings (constants, inputs, outputs)
  + User source (plugin.wgsl)
```

Layer 0 is internal and hidden. In Litten's editor, the read-only **WGSL SDK** view shows Layers 1 and 2 for the plugin's role. The read-only **Generated** view shows Layer 3 and follows your edits to `manifest.json5`.

### Where an error comes from

Each diagnostic names the layer that contains the problem. Its line and column count from 1 within that layer:

| Segment | Diagnostic `source` | Diagnostic `field` |
| :--- | :--- | :--- |
| Layer 0 (hidden internal ABI) | `compiler` | `internal_abi` |
| Layer 1 + Layer 2 (public SDK) | `compiler` | `sdk_prelude` |
| Layer 3 (manifest-generated bindings) | `compiler` | `generated_bindings` |
| User `plugin.wgsl` (including EOF) | `wgsl` | `wgsl` (or entry point name) |

### Layer 1: Universal Core SDK (`sdk/core.wgsl`)

All seven roles share the same Layer 1 (SDK version `3.0.0`). It has three sections:

| Section ID | Symbols and behavior |
| :--- | :--- |
| `constants` | `PI`, `BONE_COUNT` (`119u`), reset kinds (`RESET_NONE = 0u`, `RESET_YAW = 1u`, `RESET_FULL = 2u`, `RESET_RECENTER = 3u`, `RESET_DISCONTINUITY = 4u`), bone sources (`BONE_SOURCE_TRACKED = 0u`, `BONE_SOURCE_HELD = 2u`, `BONE_SOURCE_HEADSET = 3u`, `BONE_SOURCE_CONTROLLER = 4u`, `BONE_SOURCE_FILLED = 5u`, `BONE_SOURCE_RIGID = 6u`, `BONE_SOURCE_NONE = 255u`), all 23 `CORE_BONE_*` (`0u..=94u`), all 38 `TOE_BONE_*` (`12u..=62u`), and all 38 `FINGER_BONE_*` (`68u..=118u`) canonical indices. |
| `math` | Helpers written in WGSL (`v3_norm`, `v3_rotate_by`, `v3_unrotate_by`, `q_conj`, `q_mul`, `q_angle`), functions that run in the host (`q_from_axis_angle`, `q_from_two_vectors`, `q_slerp`, `q_to_tait_bryan_zxy`, `q_from_tait_bryan_zxy`), and the two-bone solver `two_bone_ik(...) -> TwoBoneResult`. |
| `frame` | Values for the current frame: `frame_dt_s() -> f32`, `frame_reset() -> bool`, `frame_is_preview() -> bool`, `frame_reset_kind() -> u32`, `frame_world_turn() -> vec4f`, and `body_height_m() -> f32`. |

Short vector and quaternion helpers compile into your module as 128-bit SIMD instructions. Trigonometry and the longer quaternion functions call the host, which costs a fixed amount of fuel.

### Layer 2: Functions for each role

`wgsl_sdk_document(kind)` adds only the functions available to the plugin's `kind`. Calling a function that belongs to another role is a compile error.

| `kind` | Layer 2 sections | Key public symbols |
| :--- | :--- | :--- |
| `extension` | `solved_body`, `extension` | `body_floor_z`, `body_is_calibrated`, `body_headset_active`, `body_is_airborne`, `body_bone_rot`, `body_bone_pos`, `body_bone_source`; `TrackerSample`, `TRACKER_FLAG_*`, `RIG_POSE_FLAG_*`, `rig_pose_flags_for`. |
| `filter` | `filter` | `FILTER_TORSO`..`FILTER_TOES`, `FILTER_GROUP_NONE`, `filter_count`, `filter_bone`, `filter_active`, `filter_fresh`, `filter_group`, `filter_override_ms`, `filter_reset`, `filter_sample_dt_s`, `filter_measured`, `filter_previous`, `filter_set`. |
| `skeleton` | `solver_common`, `skeleton`, `placement` | `SIDE_LEFT`, `SIDE_RIGHT`, `bone_parent`, `bone_is_rigid`, `bone_rest_offset`, `pose_source`, `pose_driven`, `pose_fresh`, `pose_sample_dt_s`, `pose_measured`; `YAW_SLOT_*`, `POSE_ANTI_SLIDE`/`POSE_FLOOR_CLIP`/`POSE_FOOT_PLANT`/`POSE_TOE_SNAP`, `pose_rot`, `pose_set`, `pose_fill`, `pose_arm_rest`, `pose_last_yaw`, `pose_yaw`, `pose_constraint`, `pose_set_constraint`, `pose_auto_foot`, `pose_use_controller`; `PLACE_*`, `place_hip_height`, `place_to_crown_local`, `place_toe_pitch`, `place_leg_*`, `place_arm_*`, and `Motion`/`RootPose`/`FootHistory`/`Leg`/`Arm` structs for `fn place()`. |
| `digits` | `solver_common`, `digits` | `solver_common` helpers plus `DIGIT_NONE`, `digit_count`, `digit_root`, `digit_ray`, `digit_index`, `digit_is_hand`, `digit_is_left`, `digit_thumb_rest`, `digit_prediction_enabled`, `body_is_airborne`, `pose_rot`, `digit_infer`, `digit_set`, `digit_local`, `digit_adjust`. |
| `steam_vr` | `solved_body`, `outputs` | `solved_body` helpers plus `OUT_WAIST..=OUT_RIGHT_ELBOW` (`0u..=7u`), `output_enabled`, `output_tracked`, `output_allow_estimated`, `output_requested`, `output_set`, `output_hide`, `output_bind`, `output_torso_base`, `output_torso_offset`, `output_torso`, `output_has`, `output_pos`, `output_rot`, `output_offset`, `output_turn`. |
| `vrchat_osc` | `solved_body`, `outputs` | Same as `steam_vr`, plus `OUT_HEAD = 8u`. |
| `vmc` | `solved_body`, `outputs`, `vmc_avatar` | Same as `vrchat_osc`, plus `OUT_LEFT_HAND = 9u`, `OUT_RIGHT_HAND = 10u`, and `VMC_JOINT_COUNT = 55u`, `VMC_NO_JOINT = 255u`, `VMC_LEFT_TOES`, `VMC_RIGHT_TOES`, `VMC_LEFT_EYE`, `VMC_RIGHT_EYE`, `VMC_JAW`, `vmc_avatar_enabled`, `vmc_joint`, `vmc_source`, `vmc_parent`, `vmc_present`, `vmc_local`, `vmc_set_local`, `vmc_hide`, `vmc_bind`, `vmc_standing_delta`, `vmc_set_root`. |

### Layer 3: Bindings generated from the manifest

Litten generates up to three sections from `manifest.json5`. It leaves out anything your manifest does not use:

- **`constants`:** Counts (`TRACKER_COUNT`, `RIG_COUNT`, `OSC_COUNT`, `VMC_BONE_COUNT`, `VMC_BLEND_COUNT`, `METER_COUNT`, `PARAM_COUNT`, `ACTION_COUNT`, `CONTROL_COUNT`), slot indices (`TRACKER_*`, `RIG_*`, `CTRL_*`, `OSC_*`, `VMC_BONE_*`, `VMC_BLEND_*`, `METER_*`), `Segmented` option constants (`CTRL_<KEY>_<OPTION>`), and rig geometry (`RIG_<ID>_REST_OFFSET`, `RIG_<ID>_DEFAULT_LENGTH`, `RIG_<ID>_MIN_LENGTH`, `RIG_<ID>_MAX_LENGTH`, `RIG_<ID>_COLOR`).
- **`inputs`:** `struct Params` and `params() -> Params` with the current control values (`switch` as `bool`, `slider` as `f32`, `segmented` as `u32`, and `button` as a `bool` that is true for one frame), plus `rig_length(k)`, `tracker_<id>() -> TrackerSample`, and `trackers() -> Trackers` when declared.
- **`outputs`:** Checked setters that take an index (`set_rig_pose`, `hide_rig_pose`, `set_osc_float`, `set_osc_int`, `set_osc_bool`, `set_vmc_bone`, `set_vmc_blend`, `set_meter`) and setters named after your IDs (`set_rig_<id>`, `hide_rig_<id>`, `set_osc_<name>`, `set_vmc_bone_<name>`, `set_vmc_blend_<name>`, `set_meter_<name>`).

Litten builds these names from your IDs. Function and field names use `snake_case` and constants use `SCREAMING_SNAKE_CASE`. It drops `/avatar/parameters/` from VRChat OSC addresses and a leading `meter_` from meter keys.

An ID that produces a WGSL reserved word or starts with a digit fails with `invalid_wgsl_identifier`. Two IDs that produce the same name, or a name the SDK already uses, fail with `wgsl_identifier_collision`.

Litten does not apply `rest_offset_m` or `default_color_argb` for you. Your code reads `RIG_<ID>_REST_OFFSET` and `RIG_<ID>_COLOR` and uses them when it sets the pose.

## Built-in stages

### Tracker filtering (`kind: 'filter'`)

Filtering is off each time Litten starts. Litten keeps your tuning and the response time you set for individual trackers (`0..=80 ms`, where `0` turns smoothing off). In `step()`, a filter goes through the new tracker samples and writes each smoothed rotation with `filter_set`:

```wgsl
fn step() {
    let p = params();
    for (var i = 0u; i < filter_count(); i++) {
        let bone = filter_bone(i);
        var ms = filter_override_ms(bone);
        if ms < 0.0 && filter_group(bone) == FILTER_TORSO {
            ms = p.torso_ms;
        }
        let dt = filter_sample_dt_s(bone);
        if ms > 0.0 && !filter_reset(bone) && dt > 0.0 && dt <= 0.25 {
            let prev = filter_previous(bone);
            let q = filter_measured(bone);
            let alpha = 1.0 - exp(-dt / (ms * 0.001));
            let fast = smoothstep(
                radians(1.0),
                radians(5.0),
                q_angle(prev, q),
            );
            filter_set(bone, q_slerp(prev, q, mix(alpha, 1.0, fast)));
        }
    }
}
```

### Main skeleton (`kind: 'skeleton'`) and Fingers & toes (`kind: 'digits'`)

- **Main skeleton:** `step()` sets rotations for the 23 core body bones. `pose_fill` keeps measured bones and `pose_set` overrides them. Read the current result with `pose_rot` and change placement options with `pose_set_constraint`, `pose_auto_foot`, and `pose_use_controller`. The optional `place()` runs after forward kinematics and updates `motion`, which holds root position, foot contact, floor clearance and controller wrist reach. Litten detects jumps itself and passes the result in `motion.jump_pelvis` and `motion.jump_flags`.
- **Fingers & toes:** This stage runs after the wrists and feet are placed. Loop over the digits with `digit_count()` and `digit_root(i)`. Read placed and measured bones with `pose_rot` and `pose_measured`. Then write an inferred bend (`digit_infer`), a world rotation (`digit_set`), a rotation relative to the parent (`digit_local`) or a local adjustment (`digit_adjust`).

### Output mappings (`vrchat_osc`, `steam_vr`, `vmc`)

Output stages map the solved body to virtual trackers and avatar joints. They work in metres and Litten coordinates. Litten then converts and sends the result:

```wgsl
// Example SteamVR output mapping with a left-foot offset tweak
fn step() {
    output_torso(OUT_WAIST, CORE_BONE_PELVIS);
    output_torso(OUT_CHEST, CORE_BONE_UPPER_CHEST);
    output_bind(
        OUT_LEFT_KNEE,
        CORE_BONE_LEFT_UPPER_LEG,
        CORE_BONE_LEFT_UPPER_LEG,
    );
    output_bind(
        OUT_RIGHT_KNEE,
        CORE_BONE_RIGHT_UPPER_LEG,
        CORE_BONE_RIGHT_UPPER_LEG,
    );
    output_bind(
        OUT_LEFT_FOOT,
        CORE_BONE_LEFT_LOWER_LEG,
        CORE_BONE_LEFT_FOOT,
    );
    output_offset(OUT_LEFT_FOOT, vec3f(0.0, 0.02, 0.0));
    output_bind(
        OUT_RIGHT_FOOT,
        CORE_BONE_RIGHT_LOWER_LEG,
        CORE_BONE_RIGHT_FOOT,
    );
    output_bind(
        OUT_LEFT_ELBOW,
        CORE_BONE_LEFT_UPPER_ARM,
        CORE_BONE_LEFT_UPPER_ARM,
    );
    output_bind(
        OUT_RIGHT_ELBOW,
        CORE_BONE_RIGHT_UPPER_ARM,
        CORE_BONE_RIGHT_UPPER_ARM,
    );
}
```

Map every requested output point or hide it with `output_hide`. A point you leave out is a fault. `vrchat_osc` also requests `OUT_HEAD`. `vmc` requests `OUT_HEAD`, `OUT_LEFT_HAND` and `OUT_RIGHT_HAND`.

On `vmc`, retarget the avatar as follows:

1. Check `vmc_avatar_enabled()` first.
2. Set the avatar root with `vmc_set_root`.
3. Go through `0u..VMC_JOINT_COUNT` in order. Parents come before children.
4. Call `if vmc_present(i) { vmc_bind(i, vmc_source(i)); }` for each joint. Five Unity joints have no matching Litten bone. Binding them without this check is a fault.

A `vrchat_osc` stage can also declare its own `vrchat_osc` parameters, and a `vmc` stage can declare `vmc_bones` and `vmc_blends`.

The `stream` field changes the panel's `subtitle`, `hint`, field order and presets on the **Stream** page. Litten keeps control of protocol names, field labels, addresses, on/off switches and network permissions. A preset takes effect only after you confirm it under **Review preset**.

## Manifest reference

The [JSON Schema](../schema/manifest.schema.json) describes the same fields in a form that validators can read.

Plain JSON is also valid. Save the file as UTF-8 without a byte order mark. Litten removes comments and embeds the manifest as compact JSON in the `"litten.rig.v1"` section of the compiled module.

### Top-level fields

| Field | Type | Required | Rules and limits |
| :--- | :--- | :--- | :--- |
| `schema_version` | `u32` | No | Defaults to `1`; if present, must be `1`. |
| `kind` | `string` | No | Defaults to `"extension"`. One of `"extension"`, `"filter"`, `"skeleton"`, `"digits"`, `"vrchat_osc"`, `"steam_vr"`, `"vmc"`. |
| `id` | `string` | Yes | `1..=64` ASCII matching `[a-z0-9._-]+`. Unique across installed plugins. |
| `name` | `string` | Yes | `1..=80` UTF-8 display name bytes. |
| `version` | `string` | Yes | `1..=32` ASCII bytes (semver recommended). |
| `author` | `string` | No | Optional author name (`<= 128` bytes). |
| `author_url` | `string` | No | Optional `https://...` attribution link (`<= 200` chars, no whitespace/control chars). |
| `description` | `string` | No | Optional summary (`<= 256` bytes). |
| `trackers` | `TrackerSlotSpec[]` | No | `extension` only. Up to `T <= 32` physical tracker slots (`id`, `name`, core `parent`, optional `default_mount_deg` in `-180..=180`). |
| `rigs` | `CustomRigSpec[]` | No | `extension` only. Up to `K <= 32` virtual 3D bones (`id`, `name`, core `parent` or earlier `"custom:<rig_id>"`, optional `rest_offset_m`, `default_length_m`, optional `min_length_m`/`max_length_m` in `(0.0, 3.0]`, optional `default_color_argb`). |
| `vrchat_osc` | `OscParamSpec[]` | No | `extension` or `vrchat_osc`. Up to `O <= 64` `/avatar/parameters/*` entries (`address <= 128` B, `value_type`: `"float"`, `"int"`, or `"bool"`). |
| `vmc_bones` | `VmcBoneSpec[]` | No | `extension` or `vmc`. Up to `V <= 32` `/VMC/Ext/Bone/Pos` extra bones (`name` `1..=128` NUL-free bytes). |
| `vmc_blends` | `VmcBlendSpec[]` | No | `extension` or `vmc`. Up to `B <= 64` `/VMC/Ext/Blend/Val` blendshapes (`name` `1..=128` NUL-free bytes). |
| `controls` | `PluginControlSpec[]` | No | All 7 roles. Up to `64` UI controls (including up to `M <= 32` meters). |
| `stream` | `StreamPanel[]` | No | Output stages (`vrchat_osc`, `steam_vr`, `vmc`) only. Sets the Stream panel's `subtitle`, `hint`, field order and presets. |

### Limits

| Limit | Constant | Value |
| :--- | :--- | :--- |
| Compiled `.wasm` binary size | `MAX_WASM_BYTES` | `2 MiB` |
| Linear memory per plugin instance | `MAX_MEMORY_BYTES` | `4 MiB` |
| JSON5 and canonical JSON manifest size | `MAX_MANIFEST_BYTES` | `64 KiB` |
| Manifest container nesting depth | `MAX_MANIFEST_NESTING_DEPTH` | `32` |
| `plugin.wgsl` source file size | `MAX_WGSL_SOURCE_BYTES` | `512 KiB` |
| One CLI request, including both source files | `MAX_REQUEST_BYTES` | `1 MiB` |
| Physical tracker slots (`T`) | `MAX_PLUGIN_TRACKERS` | `32` |
| Virtual bones (`K`, shared by all enabled plugins) | `MAX_PLUGIN_RIGS` | `32` |
| VRChat OSC parameters (`O`, shared by all active plugins) | `MAX_OSC_PARAMS` | `64` |
| Extra VMC bones (`V`, shared by all active plugins) | `MAX_VMC_BONES` | `32` |
| VMC blendshapes (`B`, shared by all active plugins) | `MAX_VMC_BLENDS` | `64` |
| UI controls per plugin | `MAX_CONTROLS` | `64` |
| Meters per plugin (`M`) | `MAX_METERS` | `32` |
| Diagnostics per validation pass | `MAX_VALIDATION_DIAGNOSTICS` | `32` |

### Controls and `visible_if`

Every entry in `manifest.controls` carries a unique `key` (`[a-z0-9._-]+`, `1..=64` B), `label` (`1..=128` B), optional `description` (`<= 256` B), optional `section` (matching a `section` control's `key` or `section` tag), `kind`, and optional `visible_if`.

| Kind (`kind.type`) | JSON5 fields | WGSL `params()` / output mapping |
| :--- | :--- | :--- |
| `section` | `collapsed_by_default` (`bool`) | Heading that groups controls. No `params()` field. |
| `switch` | `default` (`bool`) | `bool` field in `params()`. Can drive `visible_if` (`equals: 0` or `1`). |
| `slider` | `min`, `max`, `step`, `default`, `unit` | `f32` field in `params()`, host-clamped on write (`min < max`, `step >= 0`). |
| `segmented` | `options` (`1..=32` labels), `default` (`u32`) | `u32` option index in `params()`, emits `CTRL_<KEY>_<OPTION>`. Can drive `visible_if`. |
| `button` | `style` (`"secondary"`, `"primary"`, `"destructive"`) | `bool` field in `params()`, true for one frame after a click. On `skeleton`, both `step()` and `place()` see it. Recorded as `rig_action` in `.cborseq`. |
| `meter` | `min`, `max`, `unit` (`min < max`) | Read-only live bar. Write it with `set_meter_<name>(v)` or `set_meter(idx, v)`. |

Use `visible_if: { control_key: '<key>', equals: <u32> }` to show a control only when a `switch` or `segmented` control has a given value. Litten rejects a manifest whose visibility rules form a cycle, including cycles through sections.

## ABI v3 runtime and sandbox

You do not need this section to write a plugin. It describes the compiled module for anyone who inspects or debugs one.

### Module exports and memory

Every compiled ABI v3 module exports `"memory"`, `rig_abi_version() -> u32` (must return `3`), optional `rig_describe() -> u64`, `rig_init() -> u32`, `rig_step() -> i32`, and optional `rig_place() -> i32` (`skeleton` only).

`rig_init()` returns a 16-byte-aligned pointer to a fixed 256-byte `RigInitDescriptor` naming up to eight 16-byte-aligned `@binding(0..=7)` linear-memory regions. At load time, Litten verifies `abi_version == 3`, `struct_size == 256`, `kind`, `feature_flags`, exact manifest counts, exact byte sizes, 16-byte alignment, non-overlap, and per-slot 32-bit FNV-1a `schema_hash` digests:

| Binding | Buffer | Mounted roles | Size and update cadence |
| :--- | :--- | :--- | :--- |
| `@binding(0)` | `FrameHeader` | All 7 roles | `48 B` per frame (`t_us`, `seq`, `dt_s`, `height_m`, `frame_flags`, `reset_kind`, `world_turn`). |
| `@binding(1)` | `SolvedBody` | `extension`, `vrchat_osc`, `steam_vr`, `vmc` | `3,952 B` per frame (post-placement 119-bone pose, floor height, flags, packed bone sources). |
| `@binding(2)` | `LittenParams` | Any role with `K + P + A > 0` | Tight 16-B aligned `rig_lengths`, `values`, and latched `actions`. |
| `@binding(3)` | `LittenTrackers` | `extension` with `T > 0` | `64 B * T` per frame (`LittenTrackerInput`). |
| `@binding(4)` | `BodyGeometry` | `skeleton`, `digits` | `2,400 B` init-once / proportions-change-only (`0 B/frame` steady state). |
| `@binding(5)` | `RoleIo` | All 7 roles | Starts with `16 B` `FaultRecord` at offset `0` (`ExtensionIo` `16 B`, `FilterIo` `6,368 B`, `SkeletonStepIo` `1,024 B`, `DigitsIo` `4,464 B`, `DeviceOutputIo` `464 B`, `VmcOutputIo` `1,488 B`). |
| `@binding(6)` | `Motion` | `skeleton` with `fn place()` | `992 B` placement state (`RootPose`, `FootHistory[2]`, `Leg[2]`, `Arm[2]`, slim jump proposal). |
| `@binding(7)` | `LittenManifestOut` | Any role with `K + V + O + B + M > 0` | Tight 16-B aligned `rig_poses` (`48 B`), `vmc_bone_poses` (`32 B`), `osc_values` (`4 B`), `vmc_blend_values`, `meter_values`, and packed bitmask send flags. |

### Fuel costs of host functions

Fuel limits how much work a call can do. A module can import functions only from `"env"`. Each one costs a fixed amount of fuel, and a call that runs out stops with `OutOfFuel`:

| Import (`"env"`) | WASM signature | Fuel | Semantics |
| :--- | :--- | :--- | :--- |
| `litten_two_bone_ik` | `(src: i32, dst: i32) -> ()` | `80` | Analytic two-bone IK (`TwoBoneInput` `128 B` -> `TwoBoneResult` `48 B`), available on all 7 roles. |
| `sin_f32`, `cos_f32`, `tan_f32`, `asin_f32`, `acos_f32`, `exp_f32`, `log_f32` | `(f32) -> f32` | `8` | Standard IEEE-754 `f32` scalar math. |
| `atan2_f32`, `pow_f32` | `(f32, f32) -> f32` | `8` | Standard IEEE-754 two-argument scalar math. |
| `q_slerp_v128` | `(a: v128, b: v128, t: f32) -> v128` | `20` | Shortest-arc SLERP (`ygg-math`) directly in `v128` lanes. |
| `q_from_axis_angle_v128` | `(axis: v128, rad: f32) -> v128` | `20` | Axis-angle unit quaternion (`\|axis\|^2 <= 1e-14` -> identity). |
| `q_from_two_vectors_v128` | `(from: v128, to: v128) -> v128` | `20` | Shortest-arc rotation handling antipodes and near-zero vectors. |
| `q_to_tait_bryan_zxy_v128` | `(q: v128) -> v128` | `20` | Intrinsic ZXY Tait-Bryan radians `[pitch_x, roll_y, yaw_z, 0.0]`. |
| `q_from_tait_bryan_zxy_v128` | `(angles: v128) -> v128` | `20` | Unit quaternion `[x, y, z, w]` from intrinsic ZXY radians. |

### Sandbox limits

- **No JIT and no I/O:** Modules run in the `wasmi` interpreter. Network access, file access, WASI, WasmGC, multi-memory, reference types, tail calls, extended const, custom page sizes, wide arithmetic, and `start` functions are disabled.
- **Bounded memory:** Each plugin instance can use up to `4 MiB` of linear memory, one table with `1,024` elements, a `128 KiB` value stack and `128` call frames. Stage instances cannot grow their memory after loading.
- **Fuel per call:**

| Call | Fuel budget |
| :--- | :--- |
| `rig_abi_version` | `10,000` |
| `rig_describe` (fallback only) | `250,000` (`FUEL_DESCRIBE`) |
| `rig_init` | `500,000` (`FUEL_INIT`) |
| Extension `step` | `200,000` (`FUEL_STEP`) |
| Tracker `filter` `step` | `200,000` |
| Main `skeleton` `step` | `50,000` (`SKELETON_FUEL`) |
| Main `skeleton` `place` | `150,000` (`PLACEMENT_FUEL`) |
| `digits` `step` | `200,000` (`DIGITS_FUEL`) |
| Output stages (`vrchat_osc`, `steam_vr`, `vmc`) | `100,000` (`OUTPUT_FUEL`) |

### Faults

SDK setters check their arguments. An invalid index, a write to a rigid bone, a VMC joint out of order or the wrong OSC type is recorded in `FaultRecord { code, detail, sub_detail }`. Only the first fault in a call is kept. It has one of 14 `FaultCode` values (`1..=14`: `InvalidBone`, `RigidBoneWrite`, `InvalidSide`, `InvalidConstraintFlag`, `InvalidDigitBone`, `InvalidFilterTarget`, `InvalidOutputPoint`, `InvalidTorsoPoint`, `InvalidVmcJoint`, `InvalidRigIndex`, `InvalidOscIndex`, `OscTypeMismatch`, `InvalidVmcExtraIndex`, `InvalidMeterIndex`).

`StageFault` reports why a call failed: `OutOfFuel { budget, used }`, `Trap { code, fuel_used }`, `Fault(FaultRecord)` or a negative return code. Messages name the bone, device or Unity joint involved. Litten also checks that outputs are finite, lengths are not negative and quaternions are normalized (`|norm^2 - 1.0| <= 0.01`).

When an extension faults, Litten clears its outputs and other plugins continue. When a stage faults, the built-in stage takes over and your calibration is kept.

### Conflicts between plugins

Enabled extensions run in alphabetical order of `plugin.id`. All enabled extensions and active output stages share the same limits for virtual bones, VRChat OSC parameters, extra VMC bones and VMC blendshapes. Litten checks for conflicts when you create, open, reload or enable a plugin:

| Code | Field | Rule |
| :--- | :--- | :--- |
| `duplicate_plugin_id` | `id` | Another installed plugin already owns `manifest.id`. |
| `osc_address_conflict` | `vrchat_osc[i].address` | Two active plugins cannot emit the same `/avatar/parameters/*` path. |
| `vmc_bone_conflict` | `vmc_bones[i].name` | Two active plugins cannot claim the same VMC extra bone name. |
| `vmc_blend_conflict` | `vmc_blends[i].name` | Two active plugins cannot claim the same VMC blendshape name. |
| `capacity_exceeded` | `rigs`, `vrchat_osc`, `vmc_bones`, or `vmc_blends` | Activating the plugin would exceed a shared limit. |

With `--json`, the CLI writes app errors to stderr and exits with code `1`. For hot-reload failures, a `status` of `422` indicates a manifest, WGSL, ABI or probe error. Check `error`, `kept_previous` and any 1-based `diagnostics`. A `status` of `409` indicates a conflict. Check for a `conflicting_plugin_id` or a stale `expected_source_generation`. Read the current source before retrying.

## Plugins in `.cborseq` recordings

A recording contains the samples of every connected tracker, including trackers assigned to an extension. When plugins or custom stages are configured, it also contains:

- **`rig` session snapshot (`{t: 1(<unix_s>), rig: { plugins: [...] }}`):** Written at recording start and on configuration changes. Captures `id`, `version`, compiled WASM `sha256`, canonical `source_sha256` (domain-separated SHA-256 over the `(manifest.json5, plugin.wgsl)` pair), `enabled`, tracker assignments (`asg`), segment `lengths`, `mount` angles, custom tracker calibration (`cal`), control `params` (`bool`, `f32`, `u32`), optional `filter_overrides_ms`, `osc_enabled`, and `vmc_enabled`.
- **`rig_action` event (`{t: 1(<unix_s>), ev: {name: "rig_action", plugin_id, control_key}}`):** Written whenever a plugin `button` is clicked during recording.

Playback runs its own plugin instances and leaves your live plugin settings unchanged. Each time a `.cborseq` recording loops, plugins start again with fresh state and `RESET_NONE`. A recenter in the recording arrives as `RESET_RECENTER`. A GLB preview also sends `RESET_RECENTER` when the start and end of its loop do not match.

Litten looks for an installed plugin with the same compiled `sha256`. If a newer Litten version compiles the same source differently, it matches by `source_sha256` instead. A missing or different plugin produces a `RigReplayWarning` (`missing_plugin`, `wasm_mismatch`, `source_mismatch`, `load_failed`) with the recorded and installed digests. If a stage fork is missing or different, playback uses the built-in stage, or no filtering for `filter`.

## Plugin commands

| Command | Effect |
| :--- | :--- |
| `litten plugin install` | Install a bundled demo by ID. |
| `litten plugin enable` | Enable or disable an extension. |
| `litten plugin select-stage` | Select a stage fork by role. Omit the plugin ID to restore the default. |
| `litten plugin probe` | Preview a skeleton or digits solver on the Stand pose or, with `--use-demo true`, the demo clip. |
| `litten plugin reload` | Restart an instance while keeping settings and assignments. |
| `litten plugin assign-slot` | Assign or clear a tracker for a physical input slot. |
| `litten plugin filter` | Set or clear the filter response time of one tracker. |
| `litten plugin length` | Set the length of a virtual bone in metres. |
| `litten plugin reset-lengths` | Restore the lengths from the manifest. |
| `litten plugin param` | Change a control value or trigger a button. |
| `litten plugin protocols` | Enable or disable VRChat OSC and VMC outputs. |
| `litten plugin unload` | Detach a linked plugin and keep the external folder intact. |
| `litten plugin remove` | Delete a library-managed plugin and its stored files. |

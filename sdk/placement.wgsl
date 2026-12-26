// === SECTION: placement | Foot Contact & Placement | Optional fn place() constants, static geometry accessors, and Motion structs ===
// Optional `fn place()` runs after FK to edit `motion` (root, foot contact, floor clearance,
// controller wrist reach). Ballistic jump detection runs on the host and delivers a slim
// `motion.jump_pelvis` + `motion.jump_flags` proposal.

const PLACE_NO_ANCHOR: u32 = 2u;
const PLACE_ROOT_HELD: u32 = 2u;
const PLACE_ROOT_HEADSET: u32 = 3u;

const PLACE_FOOT_UNTRACKED: u32 = 0u;
const PLACE_FOOT_AIR: u32 = 1u;
const PLACE_FOOT_LOCKED: u32 = 2u;
const PLACE_FOOT_RELEASING: u32 = 3u;

const PLACE_FLOOR_GLIDING: u32 = 1u;
const PLACE_FLOOR_PENDING: u32 = 2u;

const PLACE_JUMP_AIRBORNE: u32 = 1u;
const PLACE_JUMP_LAUNCH_READY: u32 = 2u;
const PLACE_JUMP_LANDED: u32 = 4u;
const PLACE_JUMP_PELVIS_CAP: u32 = 8u;
const PLACE_JUMP_WAS_AIRBORNE: u32 = 16u;

fn place_hip_height() -> f32 {
    return _litten_geom.to_crown_hip_h.w;
}

fn place_to_crown_local() -> vec3f {
    return _litten_geom.to_crown_hip_h.xyz;
}

fn place_toe_pitch() -> f32 {
    return _litten_geom.thumb_rest_toe_pitch.w;
}

fn place_leg_thigh_offset(side: u32) -> vec3f {
    return _litten_geom.leg_geom[min(side, 1u)].thigh_offset;
}

fn place_leg_shin_offset(side: u32) -> vec3f {
    return _litten_geom.leg_geom[min(side, 1u)].shin_offset;
}

fn place_leg_ankle_rest(side: u32) -> f32 {
    return _litten_geom.leg_geom[min(side, 1u)].ankle_rest;
}

fn place_leg_toe_reach(side: u32) -> f32 {
    return _litten_geom.leg_geom[min(side, 1u)].toe_reach;
}

fn place_leg_sole(side: u32, idx: u32) -> vec3f {
    return _litten_geom.sole[min(side, 1u)][min(idx, 10u)].xyz;
}

fn place_arm_upper_offset(side: u32) -> vec3f {
    let bone = select(CORE_BONE_LEFT_UPPER_ARM, CORE_BONE_RIGHT_UPPER_ARM, side != 0u);
    return _litten_geom.rest_offset[bone].xyz;
}

fn place_arm_lower_offset(side: u32) -> vec3f {
    let bone = select(CORE_BONE_LEFT_LOWER_ARM, CORE_BONE_RIGHT_LOWER_ARM, side != 0u);
    return _litten_geom.rest_offset[bone].xyz;
}

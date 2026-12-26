// === SECTION: skeleton | Main Skeleton | Solve the 23 core body bones in step() ===
// step() fills spine, arms, legs and hands. Optional place() runs after FK to adjust
// foot contact, root placement, floor clearance and controller wrist reach.
// Use `var<private>` globals for persistent state and reset them on `frame_reset()`.

const YAW_SLOT_PELVIS: u32 = 0u;
const YAW_SLOT_LEFT_THIGH: u32 = 1u;
const YAW_SLOT_LEFT_SHIN: u32 = 2u;
const YAW_SLOT_LEFT_FOOT: u32 = 3u;
const YAW_SLOT_RIGHT_THIGH: u32 = 4u;
const YAW_SLOT_RIGHT_SHIN: u32 = 5u;
const YAW_SLOT_RIGHT_FOOT: u32 = 6u;

const POSE_ANTI_SLIDE: u32 = 1u;
const POSE_FLOOR_CLIP: u32 = 2u;
const POSE_FOOT_PLANT: u32 = 4u;
const POSE_TOE_SNAP: u32 = 8u;

// Read earlier pose_set() writes for a core bone, or its measured rotation otherwise.
// Rigid core spacers (LeftHip, RightHip) delegate to their parent (Pelvis).
fn pose_rot(bone: u32) -> vec4f {
    if bone >= BONE_COUNT {
        return vec4f(0.0, 0.0, 0.0, 1.0);
    }
    let resolved = select(bone, bone_parent(bone), bone_is_rigid(bone));
    let slot = _litten_core_slot(resolved);
    if slot >= 23u {
        return vec4f(0.0, 0.0, 0.0, 1.0);
    }
    if (_litten_skel.bone_meta[slot] & 1024u) != 0u {
        return _litten_skel.out_rot[slot];
    }
    return _litten_skel.measured_rot[slot];
}

// Set a core bone's world-space rotation (overrides measured joints too).
fn pose_set(bone: u32, rotation: vec4f) {
    let slot = _litten_core_slot(bone);
    if slot >= 23u {
        _litten_fault(1u, bone, 0u);
        return;
    }
    if bone_is_rigid(bone) {
        _litten_fault(2u, bone, 0u);
        return;
    }
    _litten_skel.out_rot[slot] = rotation;
    _litten_skel.bone_meta[slot] |= 1024u;
}

// Keep measured joints; supply a fallback world rotation when untracked.
fn pose_fill(bone: u32, fallback: vec4f) {
    if !pose_driven(bone) {
        pose_set(bone, fallback);
    }
}

fn pose_arm_rest(side: u32) -> vec4f {
    return _litten_geom.arm_rest[min(side, 1u)];
}

fn pose_last_yaw(slot: u32) -> vec4f {
    return vec4f(0.0, 0.0, _litten_skel.yaw_history[min(slot, 6u)]);
}

// Axial twist about +Z, falling back to yaw history when near upside-down.
fn pose_yaw(q: vec4f, slot: u32) -> vec4f {
    let n2 = dot(q.zw, q.zw);
    if n2 < 0.000001 {
        return pose_last_yaw(slot);
    }
    return vec4f(0.0, 0.0, q.zw * (1.0 / sqrt(n2)));
}

fn pose_constraint(flag: u32) -> bool {
    return (_litten_skel.constraints & flag) != 0u;
}

fn pose_set_constraint(flag: u32, enabled: bool) {
    const supported = POSE_ANTI_SLIDE | POSE_FLOOR_CLIP | POSE_FOOT_PLANT | POSE_TOE_SNAP;
    if (flag & ~supported) != 0u {
        _litten_fault(4u, flag, 0u);
        return;
    }
    let bits = _litten_skel.constraints;
    _litten_skel.constraints = select(bits & ~flag, bits | flag, enabled);
}

fn pose_auto_foot(side: u32, enabled: bool) {
    if side > 1u {
        _litten_fault(3u, side, 0u);
        return;
    }
    let mask = 1u << side;
    _litten_skel.auto_foot = select(
            _litten_skel.auto_foot & ~mask,
            _litten_skel.auto_foot | mask,
            enabled,
        );
}

fn pose_use_controller(side: u32, enabled: bool) {
    if side > 1u {
        _litten_fault(3u, side, 0u);
        return;
    }
    let mask = 1u << side;
    _litten_skel.controllers = select(
            _litten_skel.controllers & ~mask,
            _litten_skel.controllers | mask,
            enabled,
        );
}

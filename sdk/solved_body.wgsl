// === SECTION: solved_body | Solved Body Pose | Read-only post-placement world pose in metres and xyzw rotations ===
fn body_floor_z() -> f32 {
    return _litten_body.floor_z;
}

fn body_is_calibrated() -> bool {
    return (_litten_body.body_flags & 1u) != 0u;
}

fn body_headset_active() -> bool {
    return (_litten_body.body_flags & 2u) != 0u;
}

// Always post-placement airborne state.
fn body_is_airborne() -> bool {
    return (_litten_body.body_flags & 4u) != 0u;
}

// World-space unit rotation quaternion (xyzw). Out-of-range indices return identity.
fn body_bone_rot(bone: u32) -> vec4f {
    if bone >= BONE_COUNT {
        return vec4f(0.0, 0.0, 0.0, 1.0);
    }
    return _litten_body.bone_rot[bone];
}

// World-space distal joint position in metres (ENU). Out-of-range indices return zero.
fn body_bone_pos(bone: u32) -> vec3f {
    if bone >= BONE_COUNT {
        return vec3f(0.0);
    }
    return _litten_body.bone_pos[bone].xyz;
}

// BoneSource discriminant (BONE_SOURCE_*). Out-of-range indices return BONE_SOURCE_NONE (255u).
fn body_bone_source(bone: u32) -> u32 {
    if bone >= BONE_COUNT {
        return BONE_SOURCE_NONE;
    }
    return (_litten_body.bone_source[bone >> 2u] >> ((bone & 3u) << 3u)) & 255u;
}

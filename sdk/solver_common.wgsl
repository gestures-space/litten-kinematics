// === SECTION: solver_common | Skeleton & Digit Common | Static topology, rest offsets, and measured tracker inputs ===
const SIDE_LEFT: u32 = 0u;
const SIDE_RIGHT: u32 = 1u;

fn bone_parent(bone: u32) -> u32 {
    if bone >= BONE_COUNT {
        return CORE_BONE_PELVIS;
    }
    return _LITTEN_BONE_TOPOLOGY[bone] & 255u;
}

fn bone_is_rigid(bone: u32) -> bool {
    return bone < BONE_COUNT && (_LITTEN_BONE_TOPOLOGY[bone] & 65536u) != 0u;
}

// Rest offset from parent to joint in the joint's own rest basis (metres).
fn bone_rest_offset(bone: u32) -> vec3f {
    if bone >= BONE_COUNT {
        return vec3f(0.0);
    }
    return _litten_geom.rest_offset[bone].xyz;
}

fn pose_source(bone: u32) -> u32 {
    return _litten_solver_source(bone);
}

fn pose_driven(bone: u32) -> bool {
    return _litten_solver_driven(bone);
}

fn pose_fresh(bone: u32) -> bool {
    return _litten_solver_fresh(bone);
}

fn pose_sample_dt_s(bone: u32) -> f32 {
    return _litten_solver_sample_dt_s(bone);
}

fn pose_measured(bone: u32) -> vec4f {
    return _litten_solver_measured(bone);
}

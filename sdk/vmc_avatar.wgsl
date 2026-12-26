// === SECTION: vmc_avatar | VMC Humanoid Avatar | Retarget body rotations and edit Unity humanoid joints ===
const VMC_JOINT_COUNT: u32 = 55u;
const VMC_NO_JOINT: u32 = 255u;

// Unity joints with no default Litten source bone. Bind after their parent joint.
const VMC_LEFT_TOES: u32 = 20u;
const VMC_RIGHT_TOES: u32 = 21u;
const VMC_LEFT_EYE: u32 = 22u;
const VMC_RIGHT_EYE: u32 = 23u;
const VMC_JAW: u32 = 24u;

fn vmc_avatar_enabled() -> bool {
    return (_litten_output.avatar_flags & 1u) != 0u;
}

fn vmc_joint(bone: u32) -> u32 {
    if bone >= BONE_COUNT {
        return VMC_NO_JOINT;
    }
    return _LITTEN_VMC_JOINT_OF[bone];
}

fn vmc_source(joint: u32) -> u32 {
    if joint >= VMC_JOINT_COUNT {
        return VMC_NO_JOINT;
    }
    return _LITTEN_VMC_SOURCE[joint];
}

fn vmc_parent(joint: u32) -> u32 {
    if joint >= VMC_JOINT_COUNT {
        return VMC_NO_JOINT;
    }
    return _LITTEN_VMC_PARENT[joint];
}

fn vmc_present(joint: u32) -> bool {
    if joint >= VMC_JOINT_COUNT {
        return false;
    }
    let word = select(_litten_output.present_mask.x, _litten_output.present_mask.y, joint >= 32u);
    let bit = joint & 31u;
    return (word & (1u << bit)) != 0u;
}

fn vmc_local(joint: u32) -> vec4f {
    if joint >= VMC_JOINT_COUNT || _litten_vmc_mode(joint) != 1u {
        return vec4f(0.0, 0.0, 0.0, 1.0);
    }
    return _litten_output.local_rotation[joint];
}

fn vmc_set_local(joint: u32, rotation: vec4f) {
    if joint >= VMC_JOINT_COUNT {
        _litten_fault(9u, joint, 0u);
        return;
    }
    _litten_output.local_rotation[joint] = rotation;
    if joint == 0u {
        _litten_vmc_world_rot[0u] = q_mul(q_conj(_litten_output.reset_yaw), rotation);
        _litten_vmc_set_mode(0u, 129u);
    } else {
        let p = vmc_parent(joint);
        if p < VMC_JOINT_COUNT && _litten_vmc_has_world(p) {
            _litten_vmc_world_rot[joint] = q_mul(_litten_vmc_world_rot[p], rotation);
            _litten_vmc_set_mode(joint, 129u);
        } else {
            _litten_vmc_set_mode(joint, 1u);
        }
    }
}

fn vmc_hide(joint: u32) {
    if joint >= VMC_JOINT_COUNT {
        _litten_fault(9u, joint, 0u);
        return;
    }
    _litten_vmc_set_mode(joint, 2u);
}

// Map parents before children. Applies arms-down -> Unity T-pose rest correction.
fn vmc_bind(joint: u32, bone: u32) {
    if joint >= VMC_JOINT_COUNT {
        _litten_fault(9u, joint, bone);
        return;
    }
    if bone >= BONE_COUNT {
        _litten_fault(1u, bone, joint);
        return;
    }
    let world = normalize(q_mul(body_bone_rot(bone), _LITTEN_VMC_REST[joint]));
    if joint == 0u {
        _litten_vmc_world_rot[0u] = world;
        _litten_output.local_rotation[0u] = q_mul(_litten_output.reset_yaw, world);
        _litten_vmc_set_mode(0u, 129u);
    } else {
        let p = vmc_parent(joint);
        if p >= VMC_JOINT_COUNT || !_litten_vmc_has_world(p) {
            _litten_fault(9u, joint, p);
            return;
        }
        let parent = _litten_vmc_world_rot[p];
        _litten_vmc_world_rot[joint] = world;
        _litten_output.local_rotation[joint] = q_mul(q_conj(parent), world);
        _litten_vmc_set_mode(joint, 129u);
    }
}

fn vmc_standing_delta() -> vec3f {
    return _litten_output.standing_delta.xyz;
}

fn vmc_set_root(position: vec3f, rotation: vec4f) {
    _litten_output.root_position = vec4f(position, 0.0);
    _litten_output.root_rotation = rotation;
    _litten_output.root_written = 1u;
}

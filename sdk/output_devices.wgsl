fn output_enabled(point: u32) -> bool {
    return point < _LITTEN_OUT_MAX_POINTS && (_litten_output.enabled & (1u << point)) != 0u;
}

fn output_tracked(point: u32) -> bool {
    return point < _LITTEN_OUT_MAX_POINTS && (_litten_output.tracked & (1u << point)) != 0u;
}

fn output_allow_estimated(point: u32) -> bool {
    return point < _LITTEN_OUT_MAX_POINTS && (_litten_output.estimated & (1u << point)) != 0u;
}

fn output_requested(point: u32) -> bool {
    return output_enabled(point) && (output_tracked(point) || output_allow_estimated(point));
}

fn output_set(point: u32, position: vec3f, rotation: vec4f) {
    if point >= _LITTEN_OUT_MAX_POINTS {
        _litten_fault(7u, point, 0u);
        return;
    }
    if !output_requested(point) {
        return;
    }
    _litten_output.devices[point].position = vec4f(position, 0.0);
    _litten_output.devices[point].rotation = rotation;
    let mask = 1u << point;
    _litten_output.written |= mask;
    _litten_output.hidden &= ~mask;
}

fn output_hide(point: u32) {
    if point >= _LITTEN_OUT_MAX_POINTS {
        _litten_fault(7u, point, 0u);
        return;
    }
    let mask = 1u << point;
    _litten_output.hidden |= mask;
    _litten_output.written &= ~mask;
}

// Position from position_bone, orientation from rotation_bone.
fn output_bind(point: u32, position_bone: u32, rotation_bone: u32) {
    if point >= _LITTEN_OUT_MAX_POINTS {
        _litten_fault(7u, point, 0u);
        return;
    }
    if position_bone >= BONE_COUNT {
        _litten_fault(1u, position_bone, point);
        return;
    }
    if rotation_bone >= BONE_COUNT {
        _litten_fault(1u, rotation_bone, point);
        return;
    }
    if output_requested(point) {
        output_set(point, body_bone_pos(position_bone), body_bone_rot(rotation_bone));
    }
}

fn output_torso_base(point: u32) -> vec3f {
    if point > OUT_CHEST {
        _litten_fault(8u, point, 0u);
        return vec3f(0.0);
    }
    return _litten_output.torso_base[point].xyz;
}

fn output_torso_offset(point: u32) -> vec3f {
    if point > OUT_CHEST {
        _litten_fault(8u, point, 0u);
        return vec3f(0.0);
    }
    return _litten_output.torso_offset[point].xyz;
}

fn output_torso(point: u32, rotation_bone: u32) {
    if point > OUT_CHEST {
        _litten_fault(8u, point, 0u);
        return;
    }
    if rotation_bone >= BONE_COUNT {
        _litten_fault(1u, rotation_bone, point);
        return;
    }
    if !output_requested(point) {
        return;
    }
    let q = body_bone_rot(rotation_bone);
    let orientation = q * (1.0 / sqrt(dot(q, q)));
    let position = output_torso_base(point) + v3_rotate_by(output_torso_offset(point), orientation);
    output_set(point, position, orientation);
}

fn output_has(point: u32) -> bool {
    return point < _LITTEN_OUT_MAX_POINTS && (_litten_output.written & (1u << point)) != 0u;
}

fn output_pos(point: u32) -> vec3f {
    if !output_has(point) {
        return vec3f(0.0);
    }
    return _litten_output.devices[point].position.xyz;
}

fn output_rot(point: u32) -> vec4f {
    if !output_has(point) {
        return vec4f(0.0, 0.0, 0.0, 1.0);
    }
    return _litten_output.devices[point].rotation;
}

fn output_offset(point: u32, local_metres: vec3f) {
    if point >= _LITTEN_OUT_MAX_POINTS {
        _litten_fault(7u, point, 0u);
        return;
    }
    if output_has(point) {
        let rot = output_rot(point);
        output_set(point, output_pos(point) + v3_rotate_by(local_metres, rot), rot);
    }
}

fn output_turn(point: u32, local_turn: vec4f) {
    if point >= _LITTEN_OUT_MAX_POINTS {
        _litten_fault(7u, point, 0u);
        return;
    }
    if output_has(point) {
        output_set(point, output_pos(point), q_mul(output_rot(point), local_turn));
    }
}

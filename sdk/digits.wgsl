// === SECTION: digits | Fingers & Toes | Infer missing digit joints after wrist and foot placement ===
// step() runs after skeleton placement. Read placed wrist/foot orientations via
// pose_rot(bone_parent(root)) and measured digits via pose_measured(bone).
// Unwritten measurements are preserved; untouched unmeasured joints follow their parent.

const DIGIT_NONE: u32 = 255u;

fn digit_count() -> u32 {
    return min(_litten_digits.active_count, 20u);
}

fn digit_root(i: u32) -> u32 {
    if i >= digit_count() {
        return DIGIT_NONE;
    }
    return _litten_digits.active_roots[i];
}

// 1-based ray index (1..=20), or 0u for non-digit bones.
fn digit_ray(bone: u32) -> u32 {
    if bone >= BONE_COUNT {
        return 0u;
    }
    return (_LITTEN_BONE_TOPOLOGY[bone] >> 8u) & 255u;
}

// Digit index within its extremity (0 = thumb/big toe .. 4 = little), or DIGIT_NONE if not a digit.
fn digit_index(bone: u32) -> u32 {
    let ray = digit_ray(bone);
    if ray == 0u {
        return DIGIT_NONE;
    }
    return (ray - 1u) % 5u;
}

fn digit_is_hand(bone: u32) -> bool {
    return bone < BONE_COUNT && (_LITTEN_BONE_TOPOLOGY[bone] & 131072u) != 0u;
}

fn digit_is_left(bone: u32) -> bool {
    return bone < BONE_COUNT && (_LITTEN_BONE_TOPOLOGY[bone] & 262144u) != 0u;
}

fn digit_thumb_rest() -> vec3f {
    return _litten_geom.thumb_rest_toe_pitch.xyz;
}

fn digit_prediction_enabled() -> bool {
    return (_litten_digits.flags & 1u) != 0u;
}

// Always post-placement airborne state.
fn body_is_airborne() -> bool {
    return (_litten_digits.flags & 2u) != 0u;
}

// Read placed extremity rotation (LeftFoot/RightFoot/LeftHand/RightHand), prior world write,
// predicted basis, or measured digit rotation.
fn pose_rot(bone: u32) -> vec4f {
    if bone >= BONE_COUNT {
        return vec4f(0.0, 0.0, 0.0, 1.0);
    }
    let t = _LITTEN_BONE_TOPOLOGY[bone];
    if (t & 524288u) != 0u {
        return _litten_digits.extremity_rot[(t >> 20u) & 3u];
    }
    if (t & 65536u) != 0u {
        let p = t & 255u;
        let pt = _LITTEN_BONE_TOPOLOGY[p];
        if (pt & 524288u) != 0u {
            return _litten_digits.extremity_rot[(pt >> 20u) & 3u];
        }
        return vec4f(0.0, 0.0, 0.0, 1.0);
    }
    if (t & 65280u) != 0u {
        let slot = t >> 24u;
        let m = _litten_digits.bone_meta[slot];
        if ((m >> 16u) & 3u) == 1u {
            return _litten_digits.out_rot[slot];
        }
        if (m & 262144u) != 0u {
            return _litten_digits.predicted_rot[slot];
        }
        return _litten_digits.measured_rot[slot];
    }
    return vec4f(0.0, 0.0, 0.0, 1.0);
}

// Infer a missing digit rotation (measured world rotations always win).
fn digit_infer(bone: u32, q: vec4f) {
    if !pose_driven(bone) {
        _litten_digit_write(bone, q, 4u);
    }
}

// Override a digit joint with a world-space rotation.
fn digit_set(bone: u32, q: vec4f) {
    _litten_digit_write(bone, q, 1u);
}

// Override a digit joint with a parent-local rotation.
fn digit_local(bone: u32, q: vec4f) {
    _litten_digit_write(bone, q, 2u);
}

// Postmultiply a digit joint by a local correction.
fn digit_adjust(bone: u32, q: vec4f) {
    let slot = _litten_digit_slot(bone);
    if slot >= 76u {
        _litten_fault(5u, bone, 3u);
        return;
    }
    let mode = (_litten_digits.bone_meta[slot] >> 16u) & 3u;
    if mode == 0u {
        _litten_digit_write(bone, q, 3u);
        return;
    }
    _litten_digit_write(bone, q_mul(_litten_digits.out_rot[slot], q), mode);
}

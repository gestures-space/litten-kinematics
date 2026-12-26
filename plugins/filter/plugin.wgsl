// Small rotations converge exponentially. As the angular distance grows, pass
// through more of the measured turn so deliberate movements stay responsive.
fn smooth_rotation(bone: u32, response_ms: f32) -> vec4f {
    let q = filter_measured(bone);
    let dt = filter_sample_dt_s(bone);
    if response_ms <= 0.0 || filter_reset(bone) || dt <= 0.0 || dt > 0.25 {
        return q;
    }
    let previous = filter_previous(bone);
    let alpha = 1.0 - exp(-dt / (response_ms * 0.001));
    let moving = smoothstep(radians(1.0), radians(5.0), q_angle(previous, q));
    return q_slerp(previous, q, mix(alpha, 1.0, moving));
}

// The slider values are time constants in milliseconds. Use a device's own
// setting when present, including zero to turn smoothing off for that tracker.
fn response_ms(bone: u32) -> f32 {
    let device = filter_override_ms(bone);
    if device >= 0.0 {
        return device;
    }
    let group = filter_group(bone);
    let p = params();
    if group == FILTER_TORSO {
        return p.torso_ms;
    }
    if group == FILTER_ARMS {
        return p.arms_ms;
    }
    if group == FILTER_LEGS {
        return p.legs_ms;
    }
    if group == FILTER_HANDS {
        return p.hands_ms;
    }
    if group == FILTER_FEET {
        return p.feet_ms;
    }
    if group == FILTER_FINGERS {
        return p.fingers_ms;
    }
    return p.toes_ms;
}

fn step() {
    for(var i = 0u; i < filter_count(); i++) {
        let bone = filter_bone(i);
        let response = response_ms(bone);
        if response > 0.0 {
            filter_set(bone, smooth_rotation(bone, response));
        }
    }
}

// Spring Ribbon: permanent Litten secondary-motion demo extension (ABI v3).
// Right-handed Blender / ENU metres (+X right, +Y forward, +Z up).

// Rest orientation Rx(2.7 rad): maps local +Z -> [0, -0.427, -0.904] (hanging down behind the spine).
const RIBBON_REST_LOCAL: vec4<f32> = vec4<f32>(0.97572336, 0.0, 0.0, 0.21900669);
const WORLD_DOWN: vec3<f32> = vec3<f32>(0.0, 0.0, -1.0);
const SEG_WEIGHTS: array<f32, 3> = array<f32, 3>(0.55, 0.90, 1.25);

struct RibbonState {
    pitch: f32,
    pitch_vel: f32,
    yaw: f32,
    yaw_vel: f32,
    prev_pos: vec3<f32>,
    prev_vel: vec3<f32>,
    has_prev: u32,
}

var<private> state: RibbonState;

fn reset_state() {
    state.pitch = 0.0;
    state.pitch_vel = 0.0;
    state.yaw = 0.0;
    state.yaw_vel = 0.0;
    state.prev_pos = vec3<f32>(0.0);
    state.prev_vel = vec3<f32>(0.0);
    state.has_prev = 0u;
}

fn estimate_chest_accel(pos: vec3<f32>, dt: f32) -> vec3<f32> {
    var acc = vec3<f32>(0.0);
    if state.has_prev != 0u {
        let vel = clamp((pos - state.prev_pos) / dt, vec3<f32>(-6.0), vec3<f32>(6.0));
        acc = clamp((vel - state.prev_vel) / dt, vec3<f32>(-30.0), vec3<f32>(30.0));
        state.prev_vel = vel;
    } else {
        state.prev_vel = vec3<f32>(0.0);
    }
    state.prev_pos = pos;
    state.has_prev = 1u;
    return acc;
}

fn step_axis(
    pos_val: f32,
    vel_val: f32,
    goal: f32,
    impulse: f32,
    k: f32,
    damping: f32,
    dt: f32,
) -> vec2<f32> {
    var x = pos_val;
    var v = vel_val;
    let omega = sqrt(k);
    let c = 2.0 * damping * omega;
    let max_rate = max(omega * dt, c * dt);
    let steps = select(1u, min(u32(ceil(max_rate * 2.0)), 8u), max_rate > 0.5);
    let h = dt / f32(steps);
    let decay = exp(-0.15 * h);
    for(var i: u32 = 0u; i < steps; i = i + 1u) {
        let acc = -k * (x - goal) - c * v + impulse;
        v = (v + acc * h) * decay;
        let next_x = x + v * h;
        if next_x > 1.1 {
            x = 1.1;
            v = min(v, 0.0);
        } else if next_x < -1.1 {
            x = -1.1;
            v = max(v, 0.0);
        } else {
            x = next_x;
        }
    }
    return vec2<f32>(x, v);
}

fn step() {
    let raw_dt = frame_dt_s();
    let dt_valid = raw_dt > 0.0 && (raw_dt - raw_dt) == 0.0;
    let p = params();
    let trk = tracker_ribbon_tracker();
    if frame_reset() || p.reset_spring {
        reset_state();
    }

    let chest_pos = body_bone_pos(CORE_BONE_UPPER_CHEST);
    let chest_rot = body_bone_rot(CORE_BONE_UPPER_CHEST);
    let airborne = body_is_airborne();

    var accel_world = vec3<f32>(0.0);
    if dt_valid {
        let dt = clamp(raw_dt, 0.0005, 0.1);
        accel_world = estimate_chest_accel(chest_pos, dt);
    } else {
        state.prev_pos = chest_pos;
        state.prev_vel = vec3<f32>(0.0);
        state.has_prev = 1u;
    }
    if trk.present && (trk.flags & TRACKER_FLAG_HAS_ACCEL) != 0u {
        accel_world = clamp(trk.lin_accel, vec3<f32>(-35.0), vec3<f32>(35.0));
    }
    let accel_local = v3_unrotate_by(accel_world, chest_rot);

    var trk_pitch: f32 = 0.0;
    var trk_yaw: f32 = 0.0;
    if trk.present {
        let rel = q_mul(q_conj(chest_rot), trk.world_rot);
        let e = q_to_tait_bryan_zxy(rel);
        trk_pitch = clamp(e.x, -1.1, 1.1);
        trk_yaw = clamp(e.z, -1.1, 1.1);
    }

    let base_rest = q_mul(chest_rot, RIBBON_REST_LOCAL);
    let rest_dir = v3_norm(v3_rotate_by(vec3<f32>(0.0, 0.0, 1.0), base_rest));
    let grav_rot = q_mul(q_from_two_vectors(rest_dir, WORLD_DOWN), base_rest);
    var anchor_rot = base_rest;

    if p.drive_mode == CTRL_DRIVE_MODE_SPRING {
        anchor_rot = q_slerp(base_rest, grav_rot, p.gravity_blend);
        if dt_valid {
            let dt = clamp(raw_dt, 0.0005, 0.1);
            let lift_target = select(0.0, -0.35, airborne);
            let pitch_target = select(lift_target, trk_pitch, trk.present);
            let yaw_target = select(0.0, trk_yaw, trk.present);
            let pitch_imp = clamp(-accel_local.y * 1.4 + accel_local.z * 0.9, -45.0, 45.0);
            let yaw_imp = clamp(-accel_local.x * 1.5, -45.0, 45.0);
            let sp = step_axis(
                    state.pitch,
                    state.pitch_vel,
                    pitch_target,
                    pitch_imp,
                    p.stiffness,
                    p.damping,
                    dt,
                );
            let sy = step_axis(
                    state.yaw,
                    state.yaw_vel,
                    yaw_target,
                    yaw_imp,
                    p.stiffness,
                    p.damping,
                    dt,
                );
            state.pitch = sp.x;
            state.pitch_vel = sp.y;
            state.yaw = sy.x;
            state.yaw_vel = sy.y;
        }
    } else {
        state.pitch_vel = 0.0;
        state.yaw_vel = 0.0;
        let gain = p.direct_gain;
        if trk.present {
            state.pitch = clamp(trk_pitch * gain, -1.1, 1.1);
            state.yaw = clamp(trk_yaw * gain, -1.1, 1.1);
        } else {
            state.pitch = clamp(
                    (-accel_local.y * 0.08 + select(0.0, -0.35, airborne)) * gain,
                    -1.1,
                    1.1,
                );
            state.yaw = clamp(-accel_local.x * 0.08 * gain, -1.1, 1.1);
        }
    }

    let flare = q_from_axis_angle(vec3<f32>(1.0, 0.0, 0.0), select(0.0, -0.22, airborne));
    let root_pos = chest_pos + v3_rotate_by(RIG_RIBBON_1_REST_OFFSET, chest_rot);
    var weights = SEG_WEIGHTS;
    var cur_pos = root_pos;
    var prev_rot = chest_rot;
    var prev_len: f32 = 0.0;

    for(var seg: u32 = 0u; seg < 3u; seg = seg + 1u) {
        if seg > 0u {
            cur_pos = cur_pos + v3_rotate_by(vec3<f32>(0.0, 0.0, prev_len), prev_rot);
        }
        let seg_len = rig_length(seg);
        let w = weights[seg];
        let bend = q_from_tait_bryan_zxy(vec3<f32>(state.pitch * w, state.yaw * w, 0.0));
        var seg_rot = q_mul(anchor_rot, bend);
        if seg == 2u {
            seg_rot = q_mul(seg_rot, flare);
        }
        let pose_flags = rig_pose_flags_for(trk.present && seg == 0u, trk.flags);
        let color = select(0u, RIG_RIBBON_1_COLOR, seg == 0u);
        set_rig_pose(seg, cur_pos, seg_rot, seg_len, pose_flags, color);
        if p.enable_vmc {
            let local_off = select(
                    vec3<f32>(0.0, 0.0, prev_len),
                    RIG_RIBBON_1_REST_OFFSET,
                    seg == 0u,
                );
            set_vmc_bone(seg, local_off, q_mul(q_conj(prev_rot), seg_rot));
        }
        prev_rot = seg_rot;
        prev_len = seg_len;
    }

    let sway = clamp(q_angle(anchor_rot, prev_rot) / (0.65 * PI), 0.0, 1.0);
    set_osc_ribbon_pitch(clamp(state.pitch * (2.0 / PI), -1.0, 1.0));
    set_osc_ribbon_yaw(clamp(state.yaw * (2.0 / PI), -1.0, 1.0));
    set_osc_ribbon_airborne(airborne);
    if p.enable_vmc {
        set_vmc_blend_ribbon_sway(sway);
    }
    set_meter_ribbon_sway(sway);
}

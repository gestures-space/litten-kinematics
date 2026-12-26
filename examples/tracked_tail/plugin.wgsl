// Two-segment tail driven by one optional tracker (rig ABI v3)
// Rx(2.2 rad) turns local +Z to point back and down.
const TAIL_REST: vec4f = vec4f(0.8912074, 0.0, 0.0, 0.4535961);

var<private> smoothed_yaw: f32;

fn step() {
    let p = params();
    let trk = trackers();
    if frame_reset() || p.reset_tail {
        smoothed_yaw = 0.0;
    }

    let tail_len = rig_length(RIG_TAIL);
    let tip_len = rig_length(RIG_TAIL_TIP);
    let pelvis_pos = body_bone_pos(CORE_BONE_PELVIS);
    let pelvis_rot = body_bone_rot(CORE_BONE_PELVIS);
    let root_pos = pelvis_pos
        + v3_rotate_by(RIG_TAIL_REST_OFFSET, pelvis_rot);

    var base_rot = pelvis_rot;
    if trk.tail_base.present {
        base_rot = trk.tail_base.world_rot;
    }
    let root_rot = q_mul(base_rot, TAIL_REST);
    let root_flags = rig_pose_flags_for(
        trk.tail_base.present,
        trk.tail_base.flags,
    );

    let rel = q_mul(q_conj(pelvis_rot), base_rot);
    let tb = q_to_tait_bryan_zxy(rel);
    var yaw = tb.z;
    if p.drive_mode == CTRL_DRIVE_MODE_SMOOTH {
        let dt = clamp(frame_dt_s(), 0.001, 0.1);
        let alpha = 1.0 - exp(-dt / max(0.01, p.damping * 0.2));
        smoothed_yaw = mix(smoothed_yaw, yaw, alpha);
        yaw = smoothed_yaw;
    } else {
        smoothed_yaw = yaw;
    }

    let yaw_norm = clamp(
        (yaw * (2.0 / PI)) * p.tail_sensitivity,
        -1.0,
        1.0,
    );
    let bend = q_from_tait_bryan_zxy(
        vec3f(tb.x * 0.5, 0.0, yaw * 0.5),
    );
    let tip_rot = q_mul(q_mul(base_rot, bend), TAIL_REST);
    let tip_pos = root_pos
        + v3_rotate_by(vec3f(0.0, 0.0, tail_len), root_rot);

    set_rig_tail(root_pos, root_rot, tail_len, root_flags, 0u);
    set_rig_tail_tip(
        tip_pos,
        tip_rot,
        tip_len,
        RIG_POSE_FLAG_ACTIVE,
        0u,
    );
    set_osc_example_tail_yaw(yaw_norm);
    set_meter_tail_yaw(yaw_norm);
}

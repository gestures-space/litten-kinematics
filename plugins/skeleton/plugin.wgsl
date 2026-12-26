// Main skeleton. Rotations use xyzw in world space. +Y forward, +Z up.
// Start with NECK_SHARE for the neck or solve_arm for the resting arms.
// For seated legs try knee_pole. LOCK_LIFT_M sets the lift for release.
// lock_ankle holds a planted foot. untracked_foot sets its pitch.
// reach_wrist guides a free arm toward the controller.
// After place(), the digit solver sees the final wrists and feet.

const NECK_SHARE = 0.5;

// Fill the gaps between trackers. pose_fill keeps measured rotations.
// Use pose_set to override one. Both take absolute rotations.
fn step() {
    solve_spine();
    solve_arm(
        SIDE_LEFT,
        CORE_BONE_LEFT_SHOULDER,
        CORE_BONE_LEFT_UPPER_ARM,
        CORE_BONE_LEFT_LOWER_ARM,
        CORE_BONE_LEFT_HAND,
    );
    solve_arm(
        SIDE_RIGHT,
        CORE_BONE_RIGHT_SHOULDER,
        CORE_BONE_RIGHT_UPPER_ARM,
        CORE_BONE_RIGHT_LOWER_ARM,
        CORE_BONE_RIGHT_HAND,
    );
    solve_leg(SIDE_LEFT, CORE_BONE_LEFT_UPPER_LEG, CORE_BONE_LEFT_FOOT);
    solve_leg(SIDE_RIGHT, CORE_BONE_RIGHT_UPPER_LEG, CORE_BONE_RIGHT_FOOT);
}

// Litten now measures the joint positions implied by step(). The motion
// record contains those positions, the previous frame's history and the
// user's current switches. Edit them here before the frame is published.
fn place() {
    prepare_foot(SIDE_LEFT);
    prepare_foot(SIDE_RIGHT);
    choose_anchor();
    motion.lowest = min(lowest_joint(SIDE_LEFT), lowest_joint(SIDE_RIGHT));
    place_root();

    plant_foot(SIDE_LEFT);
    plant_foot(SIDE_RIGHT);
    clear_floor();
    reach_wrist(SIDE_LEFT);
    reach_wrist(SIDE_RIGHT);
}

// Use the lowest measured torso segment as a reference for the hips.
// The thighs supply twist around that segment's own up axis. Preserve
// torso lean and give little weight to an upside-down thigh.
fn infer_pelvis() -> vec4f {
    var torso = vec4f(0, 0, 0, 1);
    var found = false;
    for(var i = CORE_BONE_WAIST; i <= CORE_BONE_UPPER_CHEST; i++) {
        if pose_driven(i) {
            torso = pose_rot(i);
            found = true;
            break;
        }
    }
    var twist = vec2f(0);
    if pose_driven(CORE_BONE_LEFT_UPPER_LEG) {
        twist = q_mul(q_conj(torso), pose_rot(CORE_BONE_LEFT_UPPER_LEG)).zw;
    }
    if pose_driven(CORE_BONE_RIGHT_UPPER_LEG) {
        let other = q_mul(q_conj(torso), pose_rot(CORE_BONE_RIGHT_UPPER_LEG)).zw;
        twist += select(other, -other, dot(twist, other) < 0.0);
    }
    if dot(twist, twist) >= 1e-6 {
        return normalize(q_mul(torso, vec4f(0, 0, normalize(twist))));
    }
    if found {
        return torso;
    }
    if pose_driven(CORE_BONE_HEAD) {
        return pose_yaw(pose_rot(CORE_BONE_HEAD), YAW_SLOT_PELVIS);
    }
    return pose_last_yaw(YAW_SLOT_PELVIS);
}

fn solve_spine() {
    if !pose_driven(CORE_BONE_PELVIS) {
        pose_set(CORE_BONE_PELVIS, infer_pelvis());
    }

    // Bridge measured torso joints, keeping the chest independent of headset yaw.
    var lower = CORE_BONE_PELVIS;
    for(var i = CORE_BONE_WAIST; i <= CORE_BONE_UPPER_CHEST; i++) {
        if pose_driven(i) {
            lower = i;
            continue;
        }
        var upper = i + 1u;
        while upper <= CORE_BONE_UPPER_CHEST && !pose_driven(upper) {
            upper++;
        }
        if upper <= CORE_BONE_UPPER_CHEST {
            let share = f32(i - lower) / f32(upper - lower);
            pose_set(i, q_slerp(pose_rot(lower), pose_rot(upper), share));
        } else {
            pose_set(i, pose_rot(lower));
        }
    }

    let chest = pose_rot(CORE_BONE_UPPER_CHEST);
    if pose_driven(CORE_BONE_HEAD) {
        pose_fill(CORE_BONE_NECK, q_slerp(chest, pose_rot(CORE_BONE_HEAD), NECK_SHARE));
    } else {
        pose_fill(CORE_BONE_NECK, chest);
        pose_set(CORE_BONE_HEAD, pose_rot(CORE_BONE_NECK));
    }
}

fn solve_arm(side: u32, shoulder: u32, upper: u32, lower: u32, hand: u32) {
    pose_fill(shoulder, pose_rot(CORE_BONE_UPPER_CHEST));
    pose_fill(upper, q_mul(pose_rot(shoulder), pose_arm_rest(side)));
    pose_fill(lower, pose_rot(upper));
    pose_fill(hand, pose_rot(lower));
    // A fresh aligned controller can reach the wrist using the remaining unmeasured joints.
    pose_use_controller(side, true);
}

fn solve_leg(side: u32, thigh: u32, foot: u32) {
    // Inherit a tracked parent's full rotation. Otherwise hang from the nearest measured yaw.
    var anchor = CORE_BONE_PELVIS;
    for(var i = thigh; i <= foot; i++) {
        if pose_driven(i) {
            anchor = i;
            continue;
        }
        if anchor == bone_parent(i) {
            pose_set(i, pose_rot(anchor));
        } else {
            let slot = YAW_SLOT_LEFT_THIGH + 3u * side + (i - thigh);
            pose_set(i, pose_yaw(pose_rot(anchor), slot));
        }
    }
    pose_auto_foot(side, true);
}

// Require two fresh foot or shin readings and LOCK_QUIET_US of accumulated quiet time.
// Turn, acceleration and release margins follow SlimeVR's skating correction.
// Measure lift from the supporting sole. Widen release thresholds to avoid chatter.
const LOCK_LIFT_M = 0.05;
const LOCK_TURN_RAD_S = 5.8;
const LOCK_ACCEL_M_S2 = 1.0;
const LOCK_QUIET_US = 20000u;
const RELEASE_MARGIN = 1.1;
const ANCHOR_MARGIN_M = 0.015;
const STANDING_FRACTION = 0.35;

fn has_heading(forward: vec2f) -> bool {
    let length_squared = dot(forward, forward);
    // A projected unit axis cannot be longer than one, apart from rounding.
    return length_squared >= 1e-6 && length_squared <= 1.001;
}

fn flatten_foot(side: u32) -> vec4f {
    // A vertical forward axis gives no heading. Try the shin, then the thigh.
    var forward = v3_rotate_by(vec3f(0, 1, 0), motion.legs[side].shin).xy;
    if !has_heading(forward) {
        forward = v3_rotate_by(vec3f(0, 1, 0), motion.legs[side].thigh).xy;
    }
    if !has_heading(forward) {
        return vec4f(0);
    }
    let yaw = atan2(-forward.x, forward.y);
    return q_from_axis_angle(vec3f(0, 0, 1), yaw);
}

fn prepare_foot(side: u32) {
    if motion.legs[side].foot_tracked == 0u && motion.legs[side].auto_foot != 0u {
        let flat = flatten_foot(side);
        if dot(flat, flat) > 0.5 {
            motion.legs[side].foot = flat;
            motion.legs[side].sole_z = motion.legs[side].ankle.z - place_leg_ankle_rest(side);
        }
    }
}

fn forget_lock(side: u32) {
    motion.feet[side].has_lock = 0u;
    motion.feet[side].held = vec2f(0);
    motion.feet[side].release = vec3f(0);
    motion.feet[side].carried = vec3f(0);
}

fn turn_rate(side: u32) -> f32 {
    // A shin and a foot can have very different angles. Switching between
    // their sensors is not a sudden turn. A held reading adds no quiet time.
    let foot_sensor = motion.legs[side].foot_tracked;
    let q = select(motion.legs[side].shin, motion.legs[side].foot, foot_sensor != 0u);
    let same = motion.feet[side].sensor_is_foot == foot_sensor;
    let fresh = motion.legs[side].fresh != 0u;
    var rate = 0.0;
    if motion.continuous != 0u && fresh && same && motion.feet[side].has_sensor != 0u {
        let previous = motion.feet[side].previous_sensor;
        let span = motion.legs[side].span_us;
        let dt = select(motion.dt_s, f32(span) * 1e-6, span != 0u);
        // Twice the sine of the relative half-angle approximates small turns.
        let delta = q_mul(q_conj(previous), q).xyz;
        if dt > 0.0 {
            rate = 2.0 * length(delta) / dt;
        }
    }
    if fresh || motion.continuous == 0u || !same {
        motion.feet[side].previous_sensor = q;
        motion.feet[side].has_sensor = 1u;
        motion.feet[side].sensor_is_foot = foot_sensor;
    }
    return rate;
}

fn update_contact(side: u32, floor_height: f32) {
    if motion.legs[side].tracked == 0u {
        let knee_dir = motion.feet[side].knee_dir;
        motion.feet[side] = FootHistory();
        motion.feet[side].knee_dir = knee_dir;
        return;
    }
    let was = motion.feet[side].contact;
    let margin = select(1.0, RELEASE_MARGIN, was == PLACE_FOOT_LOCKED);
    let lift = motion.legs[side].sole_z - floor_height;
    let speed = turn_rate(side);
    let quiet =
        motion.continuous != 0u && (motion.jump_flags & PLACE_JUMP_WAS_AIRBORNE) == 0u
        && lift <= LOCK_LIFT_M * margin && speed <= LOCK_TURN_RAD_S * margin
        && motion.legs[side].accel_mps2 <= LOCK_ACCEL_M_S2 * margin;
    // Require two overreach frames even after a stall. Allow 1 µs of rounding in the elapsed sum.
    let overreach = motion.feet[side].unreachable >= 2u
        && motion.feet[side].unreachable_s >= 0.019999;
    if motion.continuous == 0u {
        motion.feet[side].has_ankle = 0u;
    }
    if !quiet || overreach {
        motion.feet[side].quiet_samples = 0u;
        motion.feet[side].quiet_us = 0u;
    } else if motion.legs[side].fresh != 0u {
        motion.feet[side].quiet_samples = min(255u, motion.feet[side].quiet_samples + 1u);
        let add_us = motion.legs[side].span_us;
        motion.feet[side].quiet_us = min(0xffffffffu - add_us, motion.feet[side].quiet_us) + add_us;
    }
    let ready = motion.feet[side].quiet_samples >= 2u
        && motion.feet[side].quiet_us >= LOCK_QUIET_US;
    if was == PLACE_FOOT_LOCKED {
        if motion.feet[side].quiet_samples == 0u {
            motion.feet[side].contact = PLACE_FOOT_RELEASING;
            motion.feet[side].released_s = 0.0;
        }
    } else if ready && motion.standing != 0u {
        // Preserve any visible correction while taking a new lock.
        let carry = motion.feet[side].release;
        forget_lock(side);
        if was == PLACE_FOOT_RELEASING {
            motion.feet[side].carried = carry;
        } else {
            motion.feet[side].released_s = 0.0;
        }
        motion.feet[side].contact = PLACE_FOOT_LOCKED;
        motion.feet[side].adopted = 0u;
        motion.feet[side].unreachable = 0u;
        motion.feet[side].unreachable_s = 0.0;
    } else if was == PLACE_FOOT_UNTRACKED {
        motion.feet[side].contact = PLACE_FOOT_AIR;
    }
    let locked = motion.feet[side].contact == PLACE_FOOT_LOCKED;
    if !locked {
        motion.feet[side].has_lock = 0u;
        motion.feet[side].carried = vec3f(0);
        motion.feet[side].unreachable = 0u;
        motion.feet[side].unreachable_s = 0.0;
    }
    let eligible = locked && lift <= ANCHOR_MARGIN_M;
    if eligible && motion.feet[side].eligible == 0u && motion.feet[side].adopted == 0u {
        motion.anchor = side;
        motion.feet[side].adopted = 1u;
    }
    motion.feet[side].eligible = select(0u, 1u, eligible);
}

fn choose_anchor() {
    // Compare both feet in the pelvis frame. Pinning a foot makes its
    // world-space velocity poor evidence for whether it is still on the floor.
    let left = select(1e20, motion.legs[0].sole_z, motion.legs[0].tracked != 0u);
    let right = select(1e20, motion.legs[1].sole_z, motion.legs[1].tracked != 0u);
    var reference = min(left, right);
    let height = max(motion.root.pelvis.z - motion.floor_z, -reference);
    motion.standing = select(0u, 1u, height >= STANDING_FRACTION * place_hip_height());
    if motion.feet[0].contact == PLACE_FOOT_LOCKED && motion.feet[1].contact != PLACE_FOOT_LOCKED
        && left < 1e20 {
        reference = left;
    }
    if motion.feet[1].contact == PLACE_FOOT_LOCKED && motion.feet[0].contact != PLACE_FOOT_LOCKED
        && right < 1e20 {
        reference = right;
    }
    update_contact(SIDE_LEFT, reference);
    update_contact(SIDE_RIGHT, reference);
    motion.contacts = vec2u(motion.feet[0].contact, motion.feet[1].contact);

    // The newest landing gets one handoff. If that foot lifts, prefer the
    // lower eligible foot, even if it has already carried the body before.
    if motion.anchor < 2u && motion.feet[motion.anchor].eligible != 0u {
        return;
    }
    motion.anchor = PLACE_NO_ANCHOR;
    if motion.feet[0].eligible != 0u {
        motion.anchor = SIDE_LEFT;
    }
    if motion.feet[1].eligible != 0u && (motion.anchor == PLACE_NO_ANCHOR || right < left) {
        motion.anchor = SIDE_RIGHT;
    }
    if motion.anchor != PLACE_NO_ANCHOR {
        motion.feet[motion.anchor].adopted = 1u;
    }
}

// Blend changes of support over time. An already-held ankle may have an IK
// offset. Carry that offset into the new stance instead of moving the pelvis
// by the full error on the frame the other foot lifts.
const SINK_S = 0.30;
const HEADSET_GLIDE_S = 0.75;

fn glide_keep(seconds: f32) -> f32 {
    if HEADSET_GLIDE_S <= 0.0 {
        return 0.0;
    }
    let u = clamp(seconds / HEADSET_GLIDE_S, 0.0, 1.0);
    return 1.0 - u * u * (3.0 - 2.0 * u);
}

fn follow_headset() {
    let goal = motion.headset + motion.to_crown - motion.head;
    var previous = glide_keep(motion.root.glide_s);
    if motion.root.mode != PLACE_ROOT_HEADSET || motion.root.glide_next != 0u {
        motion.root.glide = motion.root.pelvis - goal;
        motion.root.glide_s = 0.0;
        motion.root.glide_next = 0u;
        motion.root.started = 1u;
        previous = 1.0;
    }
    motion.root.glide_s = min(motion.root.glide_s + motion.dt_s, HEADSET_GLIDE_S);
    motion.gliding = select(0u, 1u, motion.root.glide_s < HEADSET_GLIDE_S);
    let keep = glide_keep(motion.root.glide_s);
    motion.root.shift = motion.root.glide * (keep - previous);
    motion.root.pelvis = goal + motion.root.glide * keep;
    motion.root.mode = PLACE_ROOT_HEADSET;
    motion.root.carry = vec2f(0);
    for(var side = 0u; side < 2u; side++) {
        if motion.feet[side].has_lock != 0u {
            motion.feet[side].lock_xy += motion.root.shift.xy;
        }
    }
    // A space change moves the floor too. Reacquiring the headset in the
    // same space or changing eye height moves only the body.
    let move_floor = select(
            motion.moving_floor == PLACE_FLOOR_GLIDING,
            motion.moving_floor == PLACE_FLOOR_PENDING,
            motion.root.started != 0u,
        );
    if move_floor {
        motion.floor_z += motion.root.shift.z;
    }
}

fn stand_on(side: u32) {
    let changed = motion.root.mode != side;
    let ease = motion.dt_s / (SINK_S + motion.dt_s);
    let floor_height = motion.floor_z - motion.legs[side].sole_z;
    if changed {
        motion.root.settle = max(0.0, motion.root.pelvis.z - floor_height);
    }
    motion.root.settle -= motion.root.settle * ease;
    var xy = motion.root.pelvis.xy;
    if motion.anti_slide != 0u && motion.feet[side].has_lock != 0u {
        if changed {
            motion.root.carry = -motion.feet[side].held;
        }
        motion.root.carry -= motion.root.carry * ease;
        xy = motion.feet[side].lock_xy - motion.legs[side].ankle.xy + motion.root.carry;
    } else {
        motion.root.carry = vec2f(0);
    }
    motion.root.pelvis = vec3f(xy, floor_height + motion.root.settle);
    motion.root.mode = side;
}

fn place_root() {
    if motion.have_headset != 0u {
        follow_headset();
        return;
    }
    let anchored = motion.anchor != PLACE_NO_ANCHOR;
    if motion.root.mode == PLACE_ROOT_HEADSET && anchored {
        // The previous lock belongs to the headset's world.
        forget_lock(motion.anchor);
    }
    let tracked = motion.legs_tracked != 0u;
    let floor_height = motion.floor_z - motion.lowest;
    let jflags = motion.jump_flags;
    if (jflags & PLACE_JUMP_PELVIS_CAP) != 0u {
        let cap = select(motion.jump_pelvis.z, floor_height, tracked);
        motion.root.pelvis.z = min(motion.root.pelvis.z, cap);
    }
    if (jflags & PLACE_JUMP_AIRBORNE) != 0u {
        var p = motion.jump_pelvis;
        if tracked && p.z < floor_height {
            p.z = floor_height;
        }
        motion.root.pelvis = p;
        motion.root.settle = 0.0;
        motion.root.mode = PLACE_ROOT_HELD;
        motion.root.carry = vec2f(0);
        return;
    }
    if (jflags & PLACE_JUMP_LAUNCH_READY) != 0u && !anchored {
        let launch_dz = select(0.0, max(0.0, floor_height - motion.root.pelvis.z), tracked);
        var p = vec3f(motion.jump_pelvis.xy, motion.jump_pelvis.z + launch_dz);
        if tracked && p.z < floor_height {
            p.z = floor_height;
        }
        motion.jump_flags = (jflags | PLACE_JUMP_AIRBORNE) & ~PLACE_JUMP_LAUNCH_READY;
        motion.root.pelvis = p;
        forget_lock(SIDE_LEFT);
        forget_lock(SIDE_RIGHT);
        motion.root.settle = 0.0;
        motion.root.mode = PLACE_ROOT_HELD;
        motion.root.carry = vec2f(0);
        return;
    }
    if (jflags & PLACE_JUMP_LANDED) != 0u {
        let ground = select(motion.jump_pelvis.z, floor_height, tracked);
        motion.root.pelvis = vec3f(motion.jump_pelvis.xy, ground);
        motion.root.mode = PLACE_ROOT_HELD;
        motion.root.carry = vec2f(0);
        return;
    }
    if anchored {
        stand_on(motion.anchor);
        return;
    }
    motion.root.mode = PLACE_ROOT_HELD;
    motion.root.carry = vec2f(0);
}

fn lowest_joint(side: u32) -> f32 {
    let joints = min(motion.legs[side].knee.z, motion.legs[side].ankle.z);
    return min(joints, motion.legs[side].sole_z);
}

fn clear_floor() {
    // The headset owns eye height. Report clipping there without lifting it.
    if motion.root.mode == PLACE_ROOT_HEADSET {
        return;
    }
    let ground = motion.floor_z - min(lowest_joint(0u), lowest_joint(1u));
    if motion.root.pelvis.z < ground {
        motion.lift = ground - motion.root.pelvis.z;
        motion.root.pelvis.z = ground;
    }
}

// Foot locks, knee direction and floor clearance. Keep a small region around
// the measured ankle where noise cannot activate a fresh IK correction.
const LOCK_SLACK_M = 0.002;
const LOCK_BLEND_M = 0.002;
const CLIP_EPSILON_M = 0.0001;
const CLIP_BLEND_M = 0.002;
const PLANT_RANGE_M = 0.10;
const TOE_SNAP_MAX_RAD = 0.8;

fn knee_pole(thigh: vec3f, ankle: vec3f, facing: vec3f) -> vec3f {
    // Near full extension the knee barely indicates a direction. Use the
    // tracker's forward axis there. When seated, preserve the measured bend
    // instead of rotating the knee around the hip-to-ankle line.
    if dot(ankle, ankle) < 1e-20 {
        return facing;
    }
    let axis = normalize(ankle);
    let bend = thigh - axis * dot(thigh, axis);
    let len = length(thigh);
    if length(bend) <= 0.05 * len {
        return facing;
    }
    let projected = facing - axis * dot(facing, axis);
    if dot(projected, projected) < 1e-20 {
        return bend;
    }
    let front = normalize(projected);
    let forward = dot(bend, front);
    if forward <= 0.05 * len {
        return front;
    }
    if forward >= 0.20 * len {
        return bend;
    }
    return mix(front, normalize(bend), smoothstep(0.05, 0.20, forward / len));
}

fn blend_turn(a: vec4f, b: vec4f, weight: f32) -> vec4f {
    if weight >= 1.0 {
        return b;
    }
    let near = select(b, -b, dot(a, b) < 0.0);
    return normalize(a + (near - a) * max(0.0, weight));
}

fn solve_knee(side: u32, goal: vec3f, facing: vec3f, weight: f32) {
    let hip = motion.legs[side].hip;
    let knee = motion.legs[side].knee;
    let ankle = motion.legs[side].ankle;
    let a = place_leg_thigh_offset(side);
    let b = place_leg_shin_offset(side);
    let thigh = motion.legs[side].thigh;
    let shin = motion.legs[side].shin;
    let pole = knee_pole(knee - hip, ankle - hip, facing);
    let full = length(a) + length(b);
    // Softening before the measured ankle would bend a leg even with zero correction.
    let soften = max((1.0 - SOFT_REACH) * full, length(ankle - hip));
    let leg = two_bone_ik(hip, goal, pole, motion.feet[side].knee_dir, a, b, thigh, shin, soften);
    motion.legs[side].thigh = blend_turn(thigh, leg.upper, weight);
    motion.legs[side].shin = blend_turn(shin, leg.lower, weight);
    motion.feet[side].knee_dir = leg.bend;
    motion.legs[side].reach = max(motion.legs[side].reach, leg.reach);
    let new_knee = hip + v3_rotate_by(a, motion.legs[side].thigh);
    let new_ankle = new_knee + v3_rotate_by(b, motion.legs[side].shin);
    motion.legs[side].knee = new_knee;
    motion.legs[side].ankle = new_ankle;
    motion.legs[side].sole_z += new_ankle.z - ankle.z;
}

fn ease_release(offset: vec3f, speed: f32, elapsed: f32, dt: f32) -> vec3f {
    let distance = length(offset.xy);
    // Ignore corrupted history. A frame with no elapsed time keeps its offset.
    if !(distance > 0.0 && distance <= 1e15 && abs(offset.z) <= 1e15) {
        return vec3f(0);
    }
    if !(dt > 0.0 && dt <= 1e15) {
        return offset;
    }
    // Blend back faster for a moving foot. A stationary one also returns
    // gently to the measured pose, with no sudden step on release.
    let fraction = mix(0.55, 0.70, clamp((distance - 0.01) / 0.04, 0.0, 1.0));
    let moving = select(0.0, speed, speed > 0.0 && speed <= 1e15);
    let warmup = select(0.0, min(elapsed / 1.75, 1.0), elapsed > 0.0);
    let rate = moving * fraction + 0.5 * warmup;
    let remaining = max(0.0, distance - rate * dt);
    return offset * (remaining / distance);
}

fn lock_ankle(side: u32, facing: vec3f) {
    let dt = motion.dt_s;
    let ankle = motion.legs[side].ankle;
    var speed = 0.0;
    if motion.feet[side].has_ankle != 0u && dt > 0.0 {
        speed = length(ankle.xy - motion.feet[side].previous_ankle.xy) / dt;
    }
    if dt > 0.0 || motion.feet[side].has_ankle == 0u {
        motion.feet[side].previous_ankle = ankle;
        motion.feet[side].has_ankle = 1u;
    }
    motion.feet[side].held = vec2f(0);
    let contact = motion.feet[side].contact;
    if motion.anti_slide == 0u {
        forget_lock(side);
        if contact == PLACE_FOOT_RELEASING {
            motion.feet[side].contact = PLACE_FOOT_AIR;
        }
        return;
    }

    let pelvis = motion.root.pelvis;
    var goal = ankle;
    if contact == PLACE_FOOT_LOCKED {
        if motion.feet[side].has_lock == 0u {
            motion.feet[side].lock_xy = pelvis.xy + ankle.xy;
            motion.feet[side].has_lock = 1u;
        }
        let pin = motion.feet[side].lock_xy;
        motion.feet[side].held = pin - (pelvis.xy + ankle.xy);
        motion.feet[side].release = vec3f(0);
        let carry = motion.feet[side].carried;
        if any(carry != vec3f(0)) {
            motion.feet[side].carried = ease_release(
                    carry,
                    speed,
                    motion.feet[side].released_s,
                    dt,
                );
            motion.feet[side].released_s += dt;
        }
        goal = vec3f(pin - pelvis.xy, ankle.z) + motion.feet[side].carried;
    } else if contact == PLACE_FOOT_RELEASING {
        let eased = ease_release(
                motion.feet[side].release,
                speed,
                motion.feet[side].released_s,
                dt,
            );
        motion.feet[side].released_s += dt;
        if length(eased.xy) < 0.001 {
            motion.feet[side].release = vec3f(0);
            motion.feet[side].contact = PLACE_FOOT_AIR;
            return;
        }
        motion.feet[side].release = eased;
        goal = ankle + eased;
    } else {
        return;
    }

    let error = length(goal - ankle);
    if error <= LOCK_SLACK_M {
        return;
    }
    if contact == PLACE_FOOT_LOCKED && motion.root.mode != side {
        // Only the lock itself counts toward release. Ignore an offset still
        // easing out of the previous stance.
        let pin = vec3f(motion.feet[side].lock_xy - pelvis.xy, ankle.z);
        let reach = length(place_leg_thigh_offset(side)) + length(place_leg_shin_offset(side));
        if length(pin - motion.legs[side].hip) > reach {
            motion.feet[side].unreachable = min(255u, motion.feet[side].unreachable + 1u);
            motion.feet[side].unreachable_s += dt;
        } else {
            motion.feet[side].unreachable = 0u;
            motion.feet[side].unreachable_s = 0.0;
        }
    }
    solve_knee(side, goal, facing, (error - LOCK_SLACK_M) / LOCK_BLEND_M);
    motion.feet[side].release = vec3f(goal.xy - ankle.xy, 0);
}

fn sole_height(side: u32, foot: vec4f) -> f32 {
    // The 11 points are the heel, five toe bases and five tips. Only
    // recompute their support height when the foot changes orientation.
    let up = v3_rotate_by(vec3f(0, 0, 1), q_conj(foot));
    var low = dot(up, place_leg_sole(side, 0u));
    for(var i = 1u; i < 11u; i++) {
        low = min(low, dot(up, place_leg_sole(side, i)));
    }
    return motion.legs[side].ankle.z + low;
}

fn untracked_foot(side: u32, floor_height: f32) {
    let flat = flatten_foot(side);
    if dot(flat, flat) < 0.5 {
        return;
    }
    let height = motion.legs[side].ankle.z - floor_height;
    let lift = height - place_leg_ankle_rest(side);
    let follow = clamp(lift / PLANT_RANGE_M, 0.0, 1.0);
    var q = q_slerp(flat, motion.legs[side].shin, follow);
    let reach = place_leg_toe_reach(side);
    if motion.toe_snap != 0u && reach > 0.0 {
        // Point the toes down only while a near-vertical shin can plausibly
        // leave them on the floor. Fade out for a folded or lifted leg.
        let vertical = (motion.legs[side].knee.z - motion.legs[side].ankle.z)
            / length(place_leg_shin_offset(side));
        let upright = clamp((vertical - 0.65) / 0.20, 0.0, 1.0);
        let close = 1.0 - clamp((height - reach) / (2.0 * reach), 0.0, 1.0);
        if close * upright > 0.0 {
            let tilt = asin(clamp(height / reach, -1.0, 1.0)) - place_toe_pitch();
            let pitch = clamp(tilt, 0.0, TOE_SNAP_MAX_RAD);
            let toes_down = q_mul(flat, q_from_axis_angle(vec3f(1, 0, 0), -pitch));
            q = q_slerp(q, toes_down, close * upright);
        }
    } else if motion.foot_plant != 0u {
        q = q_slerp(q, flat, 1.0 - follow);
    }
    motion.legs[side].foot = q;
    motion.legs[side].sole_z = sole_height(side, q);
}

fn plant_foot(side: u32) {
    var facing = motion.pelvis_rot;
    if motion.legs[side].thigh_tracked != 0u {
        facing = motion.legs[side].thigh;
    } else if motion.legs[side].tracked != 0u {
        facing = motion.legs[side].shin;
    }
    let front = v3_rotate_by(vec3f(0, 1, 0), facing);
    lock_ankle(side, front);
    if motion.root.mode == side {
        return;
    }

    let floor_height = motion.floor_z - motion.root.pelvis.z;
    let automatic = motion.legs[side].foot_tracked == 0u && motion.legs[side].auto_foot != 0u;
    if automatic {
        untracked_foot(side, floor_height);
    }
    if motion.floor_clip == 0u {
        return;
    }

    // Raising the ankle also changes a free foot's pitch. Recheck once with
    // the new pitch, then let the root deal with any remaining penetration.
    for(var correction = 0u; correction < 2u; correction++) {
        let raise = floor_height - motion.legs[side].sole_z;
        if raise <= CLIP_EPSILON_M {
            break;
        }
        let goal = motion.legs[side].ankle + vec3f(0, 0, raise);
        solve_knee(side, goal, front, (raise - CLIP_EPSILON_M) / CLIP_BLEND_M);
        motion.legs[side].clip_m += raise;
        if !automatic || correction == 1u {
            break;
        }
        untracked_foot(side, floor_height);
    }
}

// Controller wrist positions are already aligned with the body. Leave
// measured arm segments alone and solve only the free links of the chain.
const SOFT_REACH = 0.03;
const MAX_WRIST_REACH = 1.6;

fn point_bone(q: vec4f, rest: vec3f, direction: vec3f) -> vec4f {
    if dot(direction, direction) <= 1e-8 {
        return q;
    }
    let turn = q_from_two_vectors(v3_rotate_by(rest, q), direction);
    return normalize(q_mul(turn, q));
}

fn reach_wrist(side: u32) {
    if motion.arms[side].available == 0u {
        return;
    }
    let wrist = motion.arms[side].controller - motion.root.pelvis;
    let shoulder = motion.arms[side].shoulder;
    let upper = motion.arms[side].upper;
    let lower = motion.arms[side].lower;
    let a = place_arm_upper_offset(side);
    let b = place_arm_lower_offset(side);
    let full = length(a) + length(b);
    if length(wrist - shoulder) > MAX_WRIST_REACH * full {
        return;
    }
    motion.arms[side].used = 1u;
    if motion.arms[side].hand_tracked == 0u {
        // Map resting fingers (-Z) onto controller aim (+Y), thumb (+Y) upward.
        let palm = q_from_axis_angle(vec3f(1, 0, 0), radians(90.0));
        motion.arms[side].hand = normalize(q_mul(motion.arms[side].controller_rot, palm));
    }
    let upper_free = motion.arms[side].upper_tracked == 0u;
    let lower_free = motion.arms[side].lower_tracked == 0u;
    if upper_free && lower_free {
        // Keep the pole's opposite direction outside the usual forward hand workspace.
        let outward = select(-0.35, 0.35, side == SIDE_RIGHT);
        let pole = v3_rotate_by(vec3f(outward, -0.30, -0.89), motion.chest_rot);
        let arm = two_bone_ik(
                shoulder,
                wrist,
                pole,
                motion.arms[side].elbow_dir,
                a,
                b,
                upper,
                lower,
                full * (1.0 - SOFT_REACH),
            );
        motion.arms[side].upper = arm.upper;
        motion.arms[side].lower = arm.lower;
        motion.arms[side].elbow_dir = arm.bend;
    } else if upper_free {
        let elbow = wrist - v3_rotate_by(b, lower);
        motion.arms[side].upper = point_bone(upper, a, elbow - shoulder);
    } else if lower_free {
        let elbow = shoulder + v3_rotate_by(a, upper);
        motion.arms[side].lower = point_bone(lower, b, wrist - elbow);
    }
}

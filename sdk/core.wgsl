// Litten WGSL SDK (ABI v3) — Layer 1: Core
// Right-handed Blender / ENU in f32 metres: +X right, +Y forward, +Z up.
// Hamilton unit quaternions vec4f(x, y, z, w) rotate v by q * v * conj(q).
// Store persistent per-plugin state in standard WGSL module-scope `var<private>` globals
// and reset them when `frame_reset()` is true.

// === SECTION: constants | Constants & Bone Indices | PI, bone counts, reset/source discriminants, and all 99 bone indices ===
const PI: f32 = 3.14159265358979323846;
const BONE_COUNT: u32 = 119u;

const RESET_NONE: u32 = 0u;
const RESET_YAW: u32 = 1u;
const RESET_FULL: u32 = 2u;
const RESET_RECENTER: u32 = 3u;
const RESET_DISCONTINUITY: u32 = 4u;

const BONE_SOURCE_TRACKED: u32 = 0u;
const BONE_SOURCE_HELD: u32 = 2u;
const BONE_SOURCE_HEADSET: u32 = 3u;
const BONE_SOURCE_CONTROLLER: u32 = 4u;
const BONE_SOURCE_FILLED: u32 = 5u;
const BONE_SOURCE_RIGID: u32 = 6u;
const BONE_SOURCE_NONE: u32 = 255u;

// CoreBone indices (23 canonical bones pinned to litten_skeleton::BodyPart)
const CORE_BONE_PELVIS: u32 = 0u;
const CORE_BONE_WAIST: u32 = 1u;
const CORE_BONE_SPINE: u32 = 2u;
const CORE_BONE_CHEST: u32 = 3u;
const CORE_BONE_UPPER_CHEST: u32 = 4u;
const CORE_BONE_NECK: u32 = 5u;
const CORE_BONE_HEAD: u32 = 6u;
const CORE_BONE_LEFT_HIP: u32 = 7u;
const CORE_BONE_LEFT_UPPER_LEG: u32 = 8u;
const CORE_BONE_LEFT_LOWER_LEG: u32 = 9u;
const CORE_BONE_LEFT_FOOT: u32 = 10u;
const CORE_BONE_RIGHT_HIP: u32 = 35u;
const CORE_BONE_RIGHT_UPPER_LEG: u32 = 36u;
const CORE_BONE_RIGHT_LOWER_LEG: u32 = 37u;
const CORE_BONE_RIGHT_FOOT: u32 = 38u;
const CORE_BONE_LEFT_SHOULDER: u32 = 63u;
const CORE_BONE_LEFT_UPPER_ARM: u32 = 64u;
const CORE_BONE_LEFT_LOWER_ARM: u32 = 65u;
const CORE_BONE_LEFT_HAND: u32 = 66u;
const CORE_BONE_RIGHT_SHOULDER: u32 = 91u;
const CORE_BONE_RIGHT_UPPER_ARM: u32 = 92u;
const CORE_BONE_RIGHT_LOWER_ARM: u32 = 93u;
const CORE_BONE_RIGHT_HAND: u32 = 94u;

// ToeBone indices (38 canonical movable toe bones)
const TOE_BONE_LEFT_BIG_TOE_METATARSAL: u32 = 12u;
const TOE_BONE_LEFT_BIG_TOE_PROXIMAL: u32 = 13u;
const TOE_BONE_LEFT_BIG_TOE_DISTAL: u32 = 14u;
const TOE_BONE_LEFT_SECOND_TOE_METATARSAL: u32 = 16u;
const TOE_BONE_LEFT_SECOND_TOE_PROXIMAL: u32 = 17u;
const TOE_BONE_LEFT_SECOND_TOE_INTERMEDIATE: u32 = 18u;
const TOE_BONE_LEFT_SECOND_TOE_DISTAL: u32 = 19u;
const TOE_BONE_LEFT_THIRD_TOE_METATARSAL: u32 = 21u;
const TOE_BONE_LEFT_THIRD_TOE_PROXIMAL: u32 = 22u;
const TOE_BONE_LEFT_THIRD_TOE_INTERMEDIATE: u32 = 23u;
const TOE_BONE_LEFT_THIRD_TOE_DISTAL: u32 = 24u;
const TOE_BONE_LEFT_FOURTH_TOE_METATARSAL: u32 = 26u;
const TOE_BONE_LEFT_FOURTH_TOE_PROXIMAL: u32 = 27u;
const TOE_BONE_LEFT_FOURTH_TOE_INTERMEDIATE: u32 = 28u;
const TOE_BONE_LEFT_FOURTH_TOE_DISTAL: u32 = 29u;
const TOE_BONE_LEFT_LITTLE_TOE_METATARSAL: u32 = 31u;
const TOE_BONE_LEFT_LITTLE_TOE_PROXIMAL: u32 = 32u;
const TOE_BONE_LEFT_LITTLE_TOE_INTERMEDIATE: u32 = 33u;
const TOE_BONE_LEFT_LITTLE_TOE_DISTAL: u32 = 34u;
const TOE_BONE_RIGHT_BIG_TOE_METATARSAL: u32 = 40u;
const TOE_BONE_RIGHT_BIG_TOE_PROXIMAL: u32 = 41u;
const TOE_BONE_RIGHT_BIG_TOE_DISTAL: u32 = 42u;
const TOE_BONE_RIGHT_SECOND_TOE_METATARSAL: u32 = 44u;
const TOE_BONE_RIGHT_SECOND_TOE_PROXIMAL: u32 = 45u;
const TOE_BONE_RIGHT_SECOND_TOE_INTERMEDIATE: u32 = 46u;
const TOE_BONE_RIGHT_SECOND_TOE_DISTAL: u32 = 47u;
const TOE_BONE_RIGHT_THIRD_TOE_METATARSAL: u32 = 49u;
const TOE_BONE_RIGHT_THIRD_TOE_PROXIMAL: u32 = 50u;
const TOE_BONE_RIGHT_THIRD_TOE_INTERMEDIATE: u32 = 51u;
const TOE_BONE_RIGHT_THIRD_TOE_DISTAL: u32 = 52u;
const TOE_BONE_RIGHT_FOURTH_TOE_METATARSAL: u32 = 54u;
const TOE_BONE_RIGHT_FOURTH_TOE_PROXIMAL: u32 = 55u;
const TOE_BONE_RIGHT_FOURTH_TOE_INTERMEDIATE: u32 = 56u;
const TOE_BONE_RIGHT_FOURTH_TOE_DISTAL: u32 = 57u;
const TOE_BONE_RIGHT_LITTLE_TOE_METATARSAL: u32 = 59u;
const TOE_BONE_RIGHT_LITTLE_TOE_PROXIMAL: u32 = 60u;
const TOE_BONE_RIGHT_LITTLE_TOE_INTERMEDIATE: u32 = 61u;
const TOE_BONE_RIGHT_LITTLE_TOE_DISTAL: u32 = 62u;

// FingerBone indices (38 canonical movable finger bones)
const FINGER_BONE_LEFT_THUMB_METACARPAL: u32 = 68u;
const FINGER_BONE_LEFT_THUMB_PROXIMAL: u32 = 69u;
const FINGER_BONE_LEFT_THUMB_DISTAL: u32 = 70u;
const FINGER_BONE_LEFT_INDEX_METACARPAL: u32 = 72u;
const FINGER_BONE_LEFT_INDEX_PROXIMAL: u32 = 73u;
const FINGER_BONE_LEFT_INDEX_INTERMEDIATE: u32 = 74u;
const FINGER_BONE_LEFT_INDEX_DISTAL: u32 = 75u;
const FINGER_BONE_LEFT_MIDDLE_METACARPAL: u32 = 77u;
const FINGER_BONE_LEFT_MIDDLE_PROXIMAL: u32 = 78u;
const FINGER_BONE_LEFT_MIDDLE_INTERMEDIATE: u32 = 79u;
const FINGER_BONE_LEFT_MIDDLE_DISTAL: u32 = 80u;
const FINGER_BONE_LEFT_RING_METACARPAL: u32 = 82u;
const FINGER_BONE_LEFT_RING_PROXIMAL: u32 = 83u;
const FINGER_BONE_LEFT_RING_INTERMEDIATE: u32 = 84u;
const FINGER_BONE_LEFT_RING_DISTAL: u32 = 85u;
const FINGER_BONE_LEFT_LITTLE_METACARPAL: u32 = 87u;
const FINGER_BONE_LEFT_LITTLE_PROXIMAL: u32 = 88u;
const FINGER_BONE_LEFT_LITTLE_INTERMEDIATE: u32 = 89u;
const FINGER_BONE_LEFT_LITTLE_DISTAL: u32 = 90u;
const FINGER_BONE_RIGHT_THUMB_METACARPAL: u32 = 96u;
const FINGER_BONE_RIGHT_THUMB_PROXIMAL: u32 = 97u;
const FINGER_BONE_RIGHT_THUMB_DISTAL: u32 = 98u;
const FINGER_BONE_RIGHT_INDEX_METACARPAL: u32 = 100u;
const FINGER_BONE_RIGHT_INDEX_PROXIMAL: u32 = 101u;
const FINGER_BONE_RIGHT_INDEX_INTERMEDIATE: u32 = 102u;
const FINGER_BONE_RIGHT_INDEX_DISTAL: u32 = 103u;
const FINGER_BONE_RIGHT_MIDDLE_METACARPAL: u32 = 105u;
const FINGER_BONE_RIGHT_MIDDLE_PROXIMAL: u32 = 106u;
const FINGER_BONE_RIGHT_MIDDLE_INTERMEDIATE: u32 = 107u;
const FINGER_BONE_RIGHT_MIDDLE_DISTAL: u32 = 108u;
const FINGER_BONE_RIGHT_RING_METACARPAL: u32 = 110u;
const FINGER_BONE_RIGHT_RING_PROXIMAL: u32 = 111u;
const FINGER_BONE_RIGHT_RING_INTERMEDIATE: u32 = 112u;
const FINGER_BONE_RIGHT_RING_DISTAL: u32 = 113u;
const FINGER_BONE_RIGHT_LITTLE_METACARPAL: u32 = 115u;
const FINGER_BONE_RIGHT_LITTLE_PROXIMAL: u32 = 116u;
const FINGER_BONE_RIGHT_LITTLE_INTERMEDIATE: u32 = 117u;
const FINGER_BONE_RIGHT_LITTLE_DISTAL: u32 = 118u;

// === SECTION: math | Vector, Quaternion & IK Math | SIMD algebra, host-accelerated quaternion math, Tait-Bryan, and two-bone IK ===
fn v3_norm(v: vec3f) -> vec3f {
    let l2 = dot(v, v);
    if l2 > 1e-14 && (l2 - l2) == 0.0 {
        return v * (1.0 / sqrt(l2));
    }
    return vec3f(0.0);
}

fn v3_rotate_by(v: vec3f, q: vec4f) -> vec3f {
    let qv = q.xyz;
    let r2 = qv + qv;
    let r2_yzx = r2.yzx;
    let p0 = r2 * v.yzx;
    let t = (p0 - r2_yzx * v).yzx;
    let qv_yzx = qv.yzx;
    let p1 = qv * t.yzx;
    let base = v + (p1 - qv_yzx * t).yzx;
    let qw = q.www;
    return base + t * qw;
}

fn v3_unrotate_by(v: vec3f, q: vec4f) -> vec3f {
    let qv = q.xyz;
    let r2 = qv + qv;
    let r2_yzx = r2.yzx;
    let p0 = r2 * v.yzx;
    let t = (p0 - r2_yzx * v).yzx;
    let qv_yzx = qv.yzx;
    let p1 = qv * t.yzx;
    let base = v + (p1 - qv_yzx * t).yzx;
    let qw = q.www;
    return base - t * qw;
}

fn q_conj(q: vec4f) -> vec4f {
    return q * vec4f(-1.0, -1.0, -1.0, 1.0);
}

fn q_mul(a: vec4f, b: vec4f) -> vec4f {
    let s1 = b.wzyx * vec4f(1.0, -1.0, 1.0, -1.0);
    let s2 = b.zwxy * vec4f(1.0, 1.0, -1.0, -1.0);
    let s3 = b.yxwz * vec4f(-1.0, 1.0, 1.0, -1.0);
    let p0 = a.wwww * b;
    let p1 = p0 + a.xxxx * s1;
    let p2 = p1 + a.yyyy * s2;
    return p2 + a.zzzz * s3;
}

fn q_angle(a: vec4f, b: vec4f) -> f32 {
    let d = q_mul(q_conj(a), b);
    return 2.0 * atan2(length(d.xyz), abs(d.w));
}

// Host-accelerated axis-angle rotation. Non-finite axis norm^2 or norm^2 <= 1e-14 gives identity.
fn q_from_axis_angle(axis: vec3f, rad: f32) -> vec4f {
    return vec4f(0.0, 0.0, 0.0, 1.0);
}

// Host-accelerated shortest arc from_v -> to_v.
fn q_from_two_vectors(from_v: vec3f, to_v: vec3f) -> vec4f {
    return vec4f(0.0, 0.0, 0.0, 1.0);
}

// Host-accelerated shortest-arc SLERP between near-unit quaternions a and b for t in [0, 1].
fn q_slerp(a: vec4f, b: vec4f, t: f32) -> vec4f {
    return a;
}

// Host-accelerated near-unit Litten ENU quaternion to intrinsic ZXY Tait-Bryan (pitch_x, roll_y, yaw_z) in radians.
fn q_to_tait_bryan_zxy(q: vec4f) -> vec3f {
    return vec3f(0.0);
}

// Host-accelerated unit quaternion from Litten ENU intrinsic ZXY Tait-Bryan (pitch_x, roll_y, yaw_z) in radians.
fn q_from_tait_bryan_zxy(angles: vec3f) -> vec4f {
    return vec4f(0.0, 0.0, 0.0, 1.0);
}

struct TwoBoneResult {
    upper: vec4f,
    lower: vec4f,
    bend: vec3f,
    reach: f32,
}

// Analytic two-bone IK (fuel-metered host kernel, available on all plugin roles).
// origin and goal must share a frame; offsets point from each parent to its child in rest basis.
fn two_bone_ik(
    origin: vec3f,
    goal: vec3f,
    pole: vec3f,
    fallback: vec3f,
    upper_offset: vec3f,
    lower_offset: vec3f,
    upper: vec4f,
    lower: vec4f,
    soft_start: f32,
) -> TwoBoneResult {
    return _litten_solve_two_bone_ik(
            origin,
            goal,
            pole,
            fallback,
            upper_offset,
            lower_offset,
            upper,
            lower,
            soft_start,
        );
}

// === SECTION: frame | Frame Timing & Reset | Per-frame timing, reset flags, world turn, and stature ===
fn frame_dt_s() -> f32 {
    return _litten_frame.dt_s;
}

fn frame_reset() -> bool {
    return (_litten_frame.frame_flags & 1u) != 0u;
}

fn frame_is_preview() -> bool {
    return (_litten_frame.frame_flags & 2u) != 0u;
}

fn frame_reset_kind() -> u32 {
    return _litten_frame.reset_kind;
}

fn frame_world_turn() -> vec4f {
    return _litten_frame.world_turn;
}

fn body_height_m() -> f32 {
    return _litten_frame.height_m;
}

// === SECTION: extension | Extension Trackers & Rig Flags | Tracker sample struct and custom rig pose flags ===
const TRACKER_FLAG_FRESH: u32 = 1u;
const TRACKER_FLAG_HELD: u32 = 2u;
const TRACKER_FLAG_CALIBRATED: u32 = 4u;
const TRACKER_FLAG_HAS_ACCEL: u32 = 8u;
const TRACKER_FLAG_NEEDS_RESET: u32 = 16u;

const RIG_POSE_FLAG_ACTIVE: u32 = 1u;
const RIG_POSE_FLAG_TRACKED: u32 = 2u;
const RIG_POSE_FLAG_NEEDS_RESET: u32 = 4u;

struct TrackerSample {
    present: bool,
    world_rot: vec4f,
    raw_rot: vec4f,
    lin_accel: vec3f,
    age_s: f32,
    flags: u32,
}

fn rig_pose_flags_for(tracked: bool, tracker_flags: u32) -> u32 {
    if !tracked {
        return RIG_POSE_FLAG_ACTIVE;
    }
    return RIG_POSE_FLAG_ACTIVE | RIG_POSE_FLAG_TRACKED
        | select(0u, RIG_POSE_FLAG_NEEDS_RESET, (tracker_flags & TRACKER_FLAG_NEEDS_RESET) != 0u);
}

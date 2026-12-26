// === SECTION: filter | Tracker Filter | Smooth calibrated measurements before skeleton solving ===
// step() iterates over fresh calibrated tracker samples for this body frame.
// Store custom per-bone filter history in `var<private>` globals and apply
// `frame_world_turn()` when `frame_reset()` is false.

const FILTER_TORSO: u32 = 0u;
const FILTER_ARMS: u32 = 1u;
const FILTER_LEGS: u32 = 2u;
const FILTER_HANDS: u32 = 3u;
const FILTER_FEET: u32 = 4u;
const FILTER_FINGERS: u32 = 5u;
const FILTER_TOES: u32 = 6u;
const FILTER_GROUP_NONE: u32 = 255u;

// Number of fresh tracker samples packed at indices 0 .. filter_count().
fn filter_count() -> u32 {
    return min(_litten_filter.fresh_count, 97u);
}

// Canonical bone ID for fresh sample index `i`, or BONE_COUNT when out of range.
fn filter_bone(i: u32) -> u32 {
    if i >= filter_count() {
        return BONE_COUNT;
    }
    return _litten_filter.entries[i].bone;
}

fn filter_active(bone: u32) -> bool {
    let s = _litten_filter_slot(bone);
    return s < 97u && (_litten_filter.entries[s].flags & 65536u) != 0u;
}

fn filter_fresh(bone: u32) -> bool {
    let s = _litten_filter_slot(bone);
    return s < 97u && (_litten_filter.entries[s].flags & 262144u) != 0u;
}

fn filter_group(bone: u32) -> u32 {
    let s = _litten_filter_slot(bone);
    if s >= 97u || (_litten_filter.entries[s].flags & 65536u) == 0u {
        return FILTER_GROUP_NONE;
    }
    return _litten_filter.entries[s].flags & 255u;
}

// -1.0 inherits the group slider; 0.0 explicitly bypasses smoothing for this tracker.
fn filter_override_ms(bone: u32) -> f32 {
    let s = _litten_filter_slot(bone);
    if s >= 97u || (_litten_filter.entries[s].flags & 65536u) == 0u {
        return -1.0;
    }
    return f32((_litten_filter.entries[s].flags >> 8u) & 255u) - 1.0;
}

fn filter_reset(bone: u32) -> bool {
    let s = _litten_filter_slot(bone);
    return s >= 97u || (_litten_filter.entries[s].flags & 131072u) != 0u;
}

// Seconds since the preceding sample from this tracker; 0.0 on held or inactive lanes.
fn filter_sample_dt_s(bone: u32) -> f32 {
    let s = _litten_filter_slot(bone);
    if s >= 97u || (_litten_filter.entries[s].flags & 262144u) == 0u {
        return 0.0;
    }
    return _litten_filter.entries[s].sample_dt_s;
}

// Current calibrated world-space measurement for `bone` (identity if inactive).
fn filter_measured(bone: u32) -> vec4f {
    let s = _litten_filter_slot(bone);
    if s >= 97u || (_litten_filter.entries[s].flags & 65536u) == 0u {
        return vec4f(0.0, 0.0, 0.0, 1.0);
    }
    return _litten_filter.entries[s].measured;
}

// Last accepted filtered rotation (already corrected by frame_world_turn()), or measured on reset.
fn filter_previous(bone: u32) -> vec4f {
    let s = _litten_filter_slot(bone);
    if s >= 97u || (_litten_filter.entries[s].flags & 65536u) == 0u {
        return vec4f(0.0, 0.0, 0.0, 1.0);
    }
    return _litten_filter.entries[s].previous;
}

// Write a filtered unit rotation for a fresh tracker lane. Non-fresh writes fault the step.
fn filter_set(bone: u32, rotation: vec4f) {
    let s = _litten_filter_slot(bone);
    if s >= 97u || (_litten_filter.entries[s].flags & 262144u) == 0u {
        _litten_fault(6u, bone, 0u);
        return;
    }
    _litten_filter.entries[s].output = rotation;
    _litten_filter.entries[s].flags |= 524288u;
}

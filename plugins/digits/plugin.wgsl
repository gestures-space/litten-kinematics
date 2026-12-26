// Fingers and toes after wrist reach and foot placement. Each ray starts at a
// rigid spacer. The host keeps measured joints and lets untouched ones follow
// their parent. Edit the coupling here or replace the inference in solve_ray.

struct DigitRule {
    ratios: vec2f,
    caps: vec3f,
    extension: f32,
    cup: f32,
    enabled: bool,
}

fn make_rule(ratios: vec2f, caps: vec3f, extension: f32, cup: f32) -> DigitRule {
    return DigitRule(ratios, caps, extension, cup, digit_prediction_enabled());
}

fn coupling(hand: bool, index: u32) -> DigitRule {
    // Ratios give curl per radian of parent curl. Limits use radians.
    // Thumb MCP/CMC and toe ratios are estimates. Only the little finger cups.
    if hand {
        if index == 0u {
            return make_rule(
                    vec2f(9.0 / 11.0, 0.6),
                    radians(vec3f(70, 60, 80)),
                    radians(50.0),
                    0.0,
                );
        }
        let cup = select(0.0, 2.0 / 15.0, index == 4u);
        return make_rule(vec2f(1.05, 2.0 / 3.0), radians(vec3f(90, 105, 80)), radians(50.0), cup);
    }
    if index == 0u {
        return make_rule(vec2f(0.6, 0), radians(vec3f(40, 50, 0)), radians(75.0), 0.0);
    }
    return make_rule(vec2f(0.85, 2.0 / 3.0), radians(vec3f(40, 50, 40)), radians(75.0), 0.0);
}

fn curl_axis(root: u32, hand: bool, index: u32) -> vec3f {
    if !hand {
        return vec3f(-1, 0, 0);
    }
    let side = select(-1.0, 1.0, digit_is_left(root));
    if index != 0u {
        return vec3f(0, -side, 0);
    }

    // Keep the thumb axis perpendicular to the fanned thumb and curl toward the palm.
    let d = digit_thumb_rest();
    let tilt = radians(55.0);
    return vec3f(-sin(tilt), side * cos(tilt) * d.z, -side * cos(tilt) * d.y);
}

// Read signed twist in the parent's basis. A deep curl can wrap past 180°.
// Split the gap between a full curl and maximum extension at its midpoint.
// When custom limits overlap, prefer a feasible extension to an extra turn.
fn bend(relative: vec4f, axis: vec3f, span: f32, extension: f32) -> f32 {
    let projection = dot(relative.xyz, axis);
    // Opposite quaternion signs encode the same pose. At exactly 180°, use
    // positive curl, or zero twist for pure swing where atan2(0, 0) is undefined.
    if relative.w == 0.0 {
        return select(PI, 0.0, projection == 0.0);
    }
    let axial = select(projection, -projection, relative.w < 0.0);
    let angle = 2.0 * atan2(axial, abs(relative.w));
    if span > PI {
        let cut = min(0.5 * (span - 2.0 * PI - extension), -extension);
        if angle < cut {
            return angle + 2.0 * PI;
        }
    }
    return angle;
}

fn joint_turn(parent: vec4f, axis: vec3f, angle: f32) -> vec4f {
    if abs(angle) < 1e-7 {
        return parent;
    }
    return normalize(q_mul(parent, q_from_axis_angle(axis, angle)));
}

fn split_two(total: f32, ratio: f32, caps: vec2f) -> vec2f {
    if total <= 0.0 {
        return vec2f(total, 0);
    }
    let first = min(max(total / (1.0 + ratio), total - caps.y), caps.x);
    return vec2f(first, min(total - first, caps.y));
}

fn split_three(total: f32, rule: DigitRule) -> vec3f {
    if total <= 0.0 {
        return vec3f(total, 0, 0);
    }
    let ratios = rule.ratios;
    let weights = vec3f(1, ratios.x, ratios.x * ratios.y);
    // Even tiny positive ratios can carry a full curl once the other joints
    // saturate. A zero ratio explicitly leaves the corresponding joint still.
    if weights.y > 0.0 && weights.z > 0.0 && total >= rule.caps.x + rule.caps.y + rule.caps.z {
        return rule.caps;
    }
    var free = weights / (weights.x + weights.y + weights.z);
    var angles = vec3f(0);
    var remainder = total;
    // Redistribute excess in proportion to the joints still free to bend.
    // Each round either finishes or saturates at least one more joint.
    for(var round = 0u; round < 3u; round++) {
        let sum = free.x + free.y + free.z;
        if sum <= 1e-7 || remainder <= 1e-7 {
            break;
        }
        let wanted = angles + remainder * (free / sum);
        angles = min(wanted, rule.caps);
        let excess = wanted - angles;
        remainder = excess.x + excess.y + excess.z;
        free = select(free, vec3f(0), wanted >= rule.caps);
    }
    return angles;
}

// The first measured phalanx includes both the metacarpal cup and the
// intervening knuckles. Solve total = (cup ratio + joint weights) * MCP.
fn little_cup(first: u32, palm: vec4f, axis: vec3f, rule: DigitRule) -> f32 {
    var bone = first;
    var weight = 1.0;
    var span = rule.caps.x;
    if !pose_driven(bone) {
        bone++;
        weight += rule.ratios.x;
        span += rule.caps.y;
        if !pose_driven(bone) {
            bone++;
            weight += rule.ratios.x * rule.ratios.y;
            span += rule.caps.z;
        }
    }
    let relative = q_mul(q_conj(palm), pose_measured(bone));
    let total = bend(relative, axis, span, rule.extension);
    let cup = rule.cup / (rule.cup + weight) * max(total, 0.0);
    return min(cup, min(rule.cup * rule.caps.x, radians(25.0)));
}

// A tracker on either side of a missing joint constrains both curl and
// sideways swing. Split the latter evenly along the shortest arc.
fn bridge(first: vec4f, tip: vec4f, axis: vec3f, rule: DigitRule) -> vec4f {
    let relative = q_mul(q_conj(first), tip);
    let total = bend(relative, axis, rule.caps.y + rule.caps.z, rule.extension);
    let middle = split_two(total, rule.ratios.y, rule.caps.yz).x;
    var swing = joint_turn(relative, axis, -total);
    // At a half-turn either arc is equally short. Choose the same one for q and -q.
    if swing.w == 0.0 {
        let yz = select(swing.z, swing.y, swing.y != 0.0);
        if select(yz, swing.x, swing.x != 0.0) < 0.0 {
            swing = -swing;
        }
    }
    let half = q_slerp(vec4f(0, 0, 0, 1), swing, 0.5);
    return joint_turn(q_mul(first, half), axis, max(middle, 0.0));
}

fn solve_chain(first: u32, base: vec4f, axis: vec3f, rule: DigitRule, has_tip: bool) {
    let middle = first + 1u;
    let tip = first + 2u;
    let measured_first = pose_driven(first);
    let measured_tip = has_tip && pose_driven(tip);

    if pose_driven(middle) {
        let q = pose_measured(middle);
        var middle_bend = 0.0;
        if measured_first {
            if !has_tip || measured_tip {
                return;
            }
            middle_bend = bend(q_mul(q_conj(pose_measured(first)), q), axis, 0.0, 0.0);
        } else {
            let total = bend(
                    q_mul(q_conj(base), q),
                    axis,
                    rule.caps.x + rule.caps.y,
                    rule.extension,
                );
            let angles = split_two(total, rule.ratios.x, rule.caps.xy);
            // Reverse just the excess twist, leaving all spread at the base joint.
            digit_infer(first, joint_turn(q, axis, angles.x - total));
            middle_bend = angles.y;
        }
        if has_tip && !measured_tip {
            let angle = min(rule.ratios.y * max(middle_bend, 0.0), rule.caps.z);
            digit_infer(tip, joint_turn(q, axis, angle));
        }
        return;
    }

    if measured_tip {
        let q = pose_measured(tip);
        if measured_first {
            digit_infer(middle, bridge(pose_measured(first), q, axis, rule));
        } else {
            let span = rule.caps.x + rule.caps.y + rule.caps.z;
            let total = bend(q_mul(q_conj(base), q), axis, span, rule.extension);
            let angles = split_three(total, rule);
            let start = joint_turn(q, axis, angles.x - total);
            digit_infer(first, start);
            digit_infer(middle, joint_turn(start, axis, angles.y));
        }
        return;
    }

    if measured_first {
        let q = pose_measured(first);
        let angle = bend(q_mul(q_conj(base), q), axis, 0.0, 0.0);
        let next = min(rule.ratios.x * max(angle, 0.0), rule.caps.y);
        let predicted = joint_turn(q, axis, next);
        digit_infer(middle, predicted);
        if has_tip {
            digit_infer(tip, joint_turn(predicted, axis, min(rule.ratios.y * next, rule.caps.z)));
        }
    }
}

fn solve_ray(root: u32) {
    let hand = digit_is_hand(root);
    let index = digit_index(root);
    let rule = coupling(hand, index);
    if !rule.enabled {
        return;
    }
    let axis = curl_axis(root, hand, index);
    let parent = pose_rot(bone_parent(root));
    let shaft = root + 1u;
    if hand && index == 0u {
        // The thumb starts at its metacarpal.
        solve_chain(shaft, parent, axis, rule, true);
        return;
    }

    var base = parent;
    if pose_driven(shaft) {
        base = pose_measured(shaft);
    } else if hand && index == 4u && rule.cup > 0.0 {
        let cup = little_cup(shaft + 1u, parent, axis, rule);
        base = joint_turn(parent, axis, cup);
        digit_infer(shaft, base);
    }
    // The big toe has two joints after its metatarsal. All others have three.
    solve_chain(shaft + 1u, base, axis, rule, index != 0u);
}

fn step() {
    for(var i = 0u; i < digit_count(); i++) {
        solve_ray(digit_root(i));
    }
}

// VRChat OSC. Work in Litten metres (+X right, +Y forward, +Z up).
// Stream controls which points can be sent, including permission to use estimates.
fn step() {
    // Change the bone to turn the tracker and its Stream offset together.
    output_torso(OUT_WAIST, CORE_BONE_PELVIS);
    output_torso(OUT_CHEST, CORE_BONE_UPPER_CHEST);

    // To ignore the waist offset, replace its output_torso call with this line.
    // output_set(OUT_WAIST, output_torso_base(OUT_WAIST), body_bone_rot(CORE_BONE_PELVIS));
    // To apply half the offset, follow that replacement with this line.
    // output_offset(OUT_WAIST, 0.5 * output_torso_offset(OUT_WAIST));

    // The first bone supplies position, the second supplies orientation.
    output_bind(OUT_LEFT_KNEE, CORE_BONE_LEFT_UPPER_LEG, CORE_BONE_LEFT_UPPER_LEG);
    output_bind(OUT_RIGHT_KNEE, CORE_BONE_RIGHT_UPPER_LEG, CORE_BONE_RIGHT_UPPER_LEG);
    output_bind(OUT_LEFT_FOOT, CORE_BONE_LEFT_LOWER_LEG, CORE_BONE_LEFT_FOOT);
    output_bind(OUT_RIGHT_FOOT, CORE_BONE_RIGHT_LOWER_LEG, CORE_BONE_RIGHT_FOOT);
    output_bind(OUT_LEFT_ELBOW, CORE_BONE_LEFT_UPPER_ARM, CORE_BONE_LEFT_UPPER_ARM);
    output_bind(OUT_RIGHT_ELBOW, CORE_BONE_RIGHT_UPPER_ARM, CORE_BONE_RIGHT_UPPER_ARM);
    output_bind(OUT_HEAD, CORE_BONE_NECK, CORE_BONE_HEAD);

    // Move the left ankle tracker 2 cm forward in foot space.
    // output_offset(OUT_LEFT_FOOT, vec3f(0, 0.02, 0));

    // After declaring a float in vrchat_osc, send its value.
    // set_osc_float(0u, 0.5);
}

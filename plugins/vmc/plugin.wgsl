// VMC. Work in Litten metres (+X right, +Y forward, +Z up).
// Avatar and standalone devices have independent switches and destinations in Stream.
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
    output_bind(OUT_LEFT_HAND, CORE_BONE_LEFT_LOWER_ARM, CORE_BONE_LEFT_HAND);
    output_bind(OUT_RIGHT_HAND, CORE_BONE_RIGHT_LOWER_ARM, CORE_BONE_RIGHT_HAND);

    if vmc_avatar_enabled() {
        vmc_set_root(vmc_standing_delta(), vec4f(0, 0, 0, 1));
        // Retarget in parent-first order. Override the source inside this loop to
        // change the world rotation while keeping the children's world rotations.
        for(var i = 0u; i < VMC_JOINT_COUNT; i++) {
            if vmc_present(i) {
                vmc_bind(i, vmc_source(i));
            }
        }

        // To drive the avatar's left toes from the big toe, uncomment the next line.
        // vmc_bind(VMC_LEFT_TOES, TOE_BONE_LEFT_BIG_TOE_DISTAL);

        // Add a local head nod, rotating any children with it.
        // let head = vmc_joint(CORE_BONE_HEAD);
        // vmc_set_local(head, q_mul(vmc_local(head), q_from_axis_angle(vec3f(1, 0, 0), 0.1)));
        // After declaring a blend in vmc_blends, send its weight.
        // set_vmc_blend(0u, 0.5);
    }
}

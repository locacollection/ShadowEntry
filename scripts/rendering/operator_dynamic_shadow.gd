extends RefCounted
# F5.3: cast from the same visible character geometry used by gameplay.
# No secondary meshes, per-character shadow lights or simulation state.
const OPACITY := 0.62
const BLUR := 1.6
const BIAS := 0.06
const NORMAL_BIAS := 0.22

static func configure_sun(sun: DirectionalLight3D) -> void:
	sun.shadow_enabled = true
	sun.shadow_opacity = OPACITY
	sun.shadow_blur = BLUR
	sun.shadow_bias = BIAS
	sun.shadow_normal_bias = NORMAL_BIAS
	sun.directional_shadow_mode = DirectionalLight3D.SHADOW_PARALLEL_2_SPLITS
	sun.directional_shadow_blend_splits = true
	sun.directional_shadow_fade_start = 0.97

static func enable_model(root: Node3D) -> void:
	if root == null:
		return
	for node in root.find_children("*", "MeshInstance3D", true, false):
		var part := node as MeshInstance3D
		if part.mesh != null:
			part.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_ON

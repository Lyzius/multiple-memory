## Full-screen backdrop of a dialog: everything behind it is blurred and
## a little darker, and takes no clicks. Add it before the dialog's box.
class_name BlurredBackdrop
extends ColorRect

## The blur is measured in the 900 units the UI is laid out in (see
## ContentScaler), so it looks alike on every screen. Plain samples around
## each pixel, no mipmaps: works in the web build's renderer as well.
const SHADER_CODE := """shader_type canvas_item;
uniform sampler2D screen : hint_screen_texture, repeat_disable, filter_linear;
uniform float spacing = 2.4;
uniform float darken = 0.4;

void fragment() {
	vec2 step_uv = vec2(SCREEN_PIXEL_SIZE.x / SCREEN_PIXEL_SIZE.y, 1.0) * spacing / 900.0;
	vec3 sum = vec3(0.0);
	float total = 0.0;
	for (int x = -3; x <= 3; x++) {
		for (int y = -3; y <= 3; y++) {
			float weight = exp(-float(x * x + y * y) / 8.0);
			sum += textureLod(screen, SCREEN_UV + vec2(float(x), float(y)) * step_uv, 0.0).rgb * weight;
			total += weight;
		}
	}
	COLOR = vec4(sum / total * (1.0 - darken), 1.0);
}
"""

static var _shader: Shader

func _init() -> void:
	if _shader == null:
		_shader = Shader.new()
		_shader.code = SHADER_CODE
	var shader_material := ShaderMaterial.new()
	shader_material.shader = _shader
	material = shader_material
	set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)

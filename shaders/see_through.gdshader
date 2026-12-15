shader_type canvas_item;
// A soft see-through spot in a tree canopy, roof or wall that stands in front of the player,
// so you never lose Wren behind the scenery. world.gd sets it only on sprites in front of him.

uniform vec2 hole;              // the player's middle, in world pixels
uniform float radius = 30.0;
uniform float min_alpha = 0.3;   // how clear the spot gets (props use a fainter spot than trees and houses)
varying vec2 wpos;

void vertex() {
	wpos = (MODEL_MATRIX * vec4(VERTEX, 0.0, 1.0)).xy;
}

void fragment() {
	vec4 c = texture(TEXTURE, UV);
	float d = length((wpos - hole) * vec2(1.0, 0.75));
	c.a *= mix(min_alpha, 1.0, smoothstep(radius * 0.55, radius, d));
	COLOR = c;
}

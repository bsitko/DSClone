shader_type canvas_item;
// Moving water over the pre-rendered ground. The sprite's texture is the map's water picture
// (16 px per tile): red = water you can see, green/blue = which way it flows and how fast,
// alpha = foam (low) or falling water (high). Light streaks run with the current, still water
// shimmers slowly, waterfalls pour, and foam churns where the current breaks.

uniform sampler2D noise : repeat_enable, filter_linear_mipmap;
uniform vec2 map_px = vec2(640.0, 320.0);
uniform float strength = 1.0;
uniform float now = 0.0;     // seconds, advanced by world.gd (so captures can step it evenly)

float n(vec2 p) { return texture(noise, p).r; }

void fragment() {
	vec4 f = texture(TEXTURE, UV);
	float w = f.r;
	vec2 flow = (f.gb - 0.5) * 2.0;
	float sp = clamp(length(flow), 0.0, 1.0);
	vec2 p = UV * map_px / 96.0;        // noise repeats every 3 tiles
	float fall = smoothstep(0.85, 0.97, f.a);
	float foam = clamp(f.a * 2.0, 0.0, 1.0) * (1.0 - fall);

	// current: two phases of noise dragged along the flow, cross-faded so it never snaps back
	float t = now * 0.35;
	float ph0 = fract(t);
	float ph1 = fract(t + 0.5);
	vec2 drag = flow * vec2(1.0, 1.0) * 0.9;
	vec2 q = p * vec2(1.0, 1.0);
	float a0 = n(q * 1.3 - drag * ph0);
	float a1 = n(q * 1.3 - drag * ph1 + vec2(0.37, 0.61));
	float cur = mix(a0, a1, abs(ph0 * 2.0 - 1.0));
	float c2 = mix(n(q * 3.1 - drag * ph0 * 1.7 + 0.2), n(q * 3.1 - drag * ph1 * 1.7 + 0.71), abs(ph0 * 2.0 - 1.0));
	cur = cur * 0.6 + c2 * 0.4;

	// still water: slow crossing ripples
	float r1 = n(p * 4.5 + vec2(now * 0.035, now * 0.022));
	float r2 = n(p * 5.2 + vec2(-now * 0.028, now * 0.033) + 0.5);
	float rip = r1 - r2;

	float glint_flow = smoothstep(0.64, 0.8, cur) * (0.08 + 0.5 * sp);
	float trough = smoothstep(0.42, 0.25, cur) * 0.5 * sp;
	float glint_still = smoothstep(0.1, 0.22, rip) * 0.13;
	float light = max(glint_flow, glint_still * (1.0 - sp));

	// foam: churning flecks, carried downstream
	float fl = mix(n(q * 5.0 - drag * ph0 * 2.0), n(q * 5.0 - drag * ph1 * 2.0 + 0.3), abs(ph0 * 2.0 - 1.0));
	light = max(light, smoothstep(0.55, 0.72, fl) * foam * 0.75);

	// falling water: streaks pouring down fast
	float st = n(vec2(p.x * 3.5, p.y * 0.45 - now * 1.6));
	float st2 = n(vec2(p.x * 7.0 + 0.3, p.y * 0.8 - now * 2.3));
	float fallv = smoothstep(0.45, 0.75, st * 0.6 + st2 * 0.4);
	light = mix(light, fallv * 0.85, fall);
	float dark = mix(trough, smoothstep(0.4, 0.2, st) * 0.45, fall);

	vec3 lc = vec3(0.86, 0.93, 0.95);
	vec3 dc = vec3(0.04, 0.09, 0.09);
	float a = max(light, dark);
	vec3 col = light >= dark ? lc : dc;
	COLOR = vec4(col, a * 0.5 * w * strength);
}

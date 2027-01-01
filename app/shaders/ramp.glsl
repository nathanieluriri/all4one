// A run of up to MOST colours, along a line or from a middle to all sides, without a texture.
uniform vec4 uAt;
uniform float uRound;
uniform vec4 uColors[MOST];
uniform float uStops[MOST];

out vec4 color;

void main() {
  vec2 p = FlutterFragCoord().xy - uAt.xy;
  float t = mix(dot(p, uAt.zw), length(p) * uAt.z, uRound);
  vec4 c = uColors[0];
  for (int i = 1; i < MOST; i++) {
    c = mix(c, uColors[i], clamp((t - uStops[i - 1]) / max(uStops[i] - uStops[i - 1], 0.00001), 0.0, 1.0));
  }
  color = vec4(c.rgb * c.a, c.a);
}

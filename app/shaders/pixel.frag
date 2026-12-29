#version 460 core
#include <flutter/runtime_effect.glsl>

precision highp float;

// Every pixel of a small picture to the nearest colour of a palette, with a 4 x 4 ordered dither.
uniform vec2 uSize;
uniform float uSpread;
uniform float uFlip;
uniform sampler2D uPicture;
uniform sampler2D uPalette;

out vec4 color;

float bit(float v, float of) { return mod(floor(v / of), 2.0); }

void main() {
  vec2 p = floor(FlutterFragCoord().xy);
  vec2 uv = (p + 0.5) / uSize;
  if (uFlip > 0.5) uv.y = 1.0 - uv.y;
  vec4 c = texture(uPicture, uv);
  float x0 = bit(p.x, 1.0), y0 = bit(p.y, 1.0), x1 = bit(p.x, 2.0), y1 = bit(p.y, 2.0);
  float bayer = 8.0 * abs(x0 - y0) + 4.0 * y0 + 2.0 * abs(x1 - y1) + y1;
  vec3 v = clamp(c.rgb / max(c.a, 0.5) * 255.0 + ((bayer + 0.5) / 16.0 - 0.5) * uSpread, 0.0, 255.0);
  vec3 q = floor(v / 8.0);
  // One way out only: compilers on Windows may refuse a sampler beside an early return.
  color = step(0.5, c.a) * vec4(texture(uPalette, vec2((q.g * 32.0 + q.b + 0.5) / 1024.0, (q.r + 0.5) / 32.0)).rgb, 1.0);
}

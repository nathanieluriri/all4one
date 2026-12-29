#version 460 core
precision highp float;
#include <flutter/runtime_effect.glsl>

// One pass, no textures. All lengths are logical pixels. The number in front is the setFloat index.
uniform vec4 uBase;    //  0 seconds, one device pixel, night 1 or day 0, how far two shapes reach for each other
uniform vec4 uTint;    //  4 rgb, how much the rainbow leans to it
uniform vec4 uFlow;    //  8 centre of the pattern, turn of the swirl, pixels per cell of noise
uniform vec4 uPull;    // 12 centre, vector
uniform vec4 uPop;     // 16 centre, progress 0..1, reach
uniform vec4 uQuiet;   // 20 centre, half size of the calm patch under a label
uniform vec4 uMore;    // 24 radius of what is pulled, reach of the swirl, strength of the shadow, spare
uniform vec4 uBox[6];  // 28 centre, half size
uniform vec4 uLook[6]; // 52 corner radius, strength, extra thickness in nm, wobble
out vec4 fragColor;

vec4 corners(vec2 i) {
  vec4 x = fract((i.xxxx + vec4(0., 1., 0., 1.)) * .1031);
  vec4 y = fract((i.yyyy + vec4(0., 0., 1., 1.)) * .1031);
  vec4 s = x * (y + 33.33) + y * (x + 33.33) + x * (x + 33.33);
  return fract((x + y + 2. * s) * (x + s));
}

// Value noise 0..1 in x, its slope in yz.
vec3 noise(vec2 p) {
  vec2 i = floor(p), f = p - i, u = f * f * f * (f * (f * 6. - 15.) + 10.);
  vec4 c = corners(i);
  vec2 k = c.yz - c.x;
  float m = c.x - c.y - c.z + c.w;
  return vec3(c.x + dot(k, u) + m * u.x * u.y, 30. * f * f * (f * (f - 2.) + 1.) * (k + m * u.yx));
}

// Thin-film interference: what a layer of soap nm thick reflects at six wavelengths.
vec3 film(float nm, float cosT) {
  float o = 8.3755 * nm * cosT;
  vec3 a = sin(o / vec3(645., 595., 545.)), b = sin(o / vec3(500., 465., 430.));
  float wash = 1. - exp(-max(0., nm - 160.) * .00042);
  a = mix(a * a, vec3(.5), wash);
  b = mix(b * b, vec3(.5), wash);
  vec3 c = mat3(.85, .06, .0, .54, .37, .0, .11, .58, .07) * a + mat3(.0, .46, .39, .02, .15, .79, .31, .02, .67) * b;
  c = mix(vec3(dot(c, vec3(.299, .587, .114))), c, 1.58);
  return pow(clamp(c, 1e-4, 1.25), vec3(.92)) * smoothstep(14., 62., nm);
}

float bell(float x) { return exp(-x * x); }

// The reflection of a studio window on the curved film.
float window(vec2 n, vec2 l) {
  float r = length(n);
  return smoothstep(.40, .56, r) * smoothstep(.95, .82, r) * smoothstep(.56, .84, dot(n, l) / max(r, 1e-3));
}

void main() {
  vec2 p = FlutterFragCoord().xy;
  float time = uBase.x, px = uBase.y, night = uBase.z, blend = uBase.w;

  float tug = length(uPull.zw);
  if (tug > .01) {
    vec2 u = uPull.zw / tug, w = vec2(-u.y, u.x), c = p - uPull.xy;
    float R = uMore.x, s = dot(c, u), k = smoothstep(-R, R + tug, s);
    p = uPull.xy + u * (s - tug * k) + w * dot(c, w) * (1. + .6 * tug / R * k);
  }

  // Smooth union of rounded boxes. Carried along: edge direction g, place inside the shape v,
  // m (depth, strength, extra nm, how round the corners are) and the distance of the shadow.
  float d = 1e5, shade = 1e3;
  vec2 g = vec2(0.), v = vec2(0.);
  vec4 m = vec4(1.);
  for (int i = 0; i < 6; i++) {
    vec4 b = uBox[i], a = uLook[i];
    if (b.z > .5) {
      vec2 c = p - b.xy, q = abs(c) - b.zw + a.x, o = max(q, 0.), w = c / b.zw;
      float l = length(o), s = min(b.z, b.w);
      vec2 n = sign(c) * (l > 0. ? o / max(l, 1e-4) : step(q.yx, q));
      float e = min(max(q.x, q.y), 0.) + l - a.x - a.w * (n.x * n.x - n.y * n.y);
      float h = clamp(.5 + .5 * (e - d) / blend, 0., 1.), wide = smoothstep(-2.5 * blend, 2.5 * blend, e - d);
      w *= sqrt(max(vec2(.1), 1. - .5 * w.yx * w.yx));  // box to disc: no creases in the corners
      d = mix(e, d, h) - blend * h * (1. - h);
      g = mix(n, g, h);
      v = mix(w, v, wide);
      m = mix(vec4(s, a.yz, max(a.x / s, .1)), m, wide);
      float soft = min(18., s * .8), f = e / soft - dot(n, vec2(.05, .30)), j = clamp(.5 + f - shade, 0., 1.);
      shade = mix(f, shade, j) - .5 * j * (1. - j);
    }
  }
  float steep = length(g);
  d /= max(steep, clamp(d * .2, .35, 1.));  // in a neck the union underrates the distance
  g /= sqrt(steep * steep + .02);

  // The tear: a hole with an uneven edge that races outwards.
  float gone = 1e3;
  vec2 away = vec2(0.);
  if (uPop.z > 0.) {
    vec2 c = p - uPop.xy;
    float l = length(c), R = uPop.z * uPop.w;
    away = c / max(l, 1e-3);
    gone = l - R * (1. + .50 * noise(away * 1.6 + uPop.w).x + .16 * noise(away * 5.5 + R * .03).x);
  }

  // Outside: a soft shadow on light pages, a faint glow on dark ones. Most pixels end here.
  float rim = max(d, -gone), skin = smoothstep(.75 * px, -.75 * px, rim);
  vec4 under = mix(vec4(.019, .019, .034, .08), vec4(uTint.rgb * .09, .02), night) * uMore.z * smoothstep(1., -.25, shade) * smoothstep(0., 12., gone);
  if (skin <= 0.) { fragColor = under; return; }

  // Surface normal: a pillow inside, the true edge direction at the rim.
  float bead = exp(-max(gone, 0.) * .30), rho = clamp(1. + d / m.x, 0., 1.);
  vec2 n = mix(v, g * rho, smoothstep(1. - m.w, 1., rho)) - away * bead * .9;

  // The film flows: swirl, then one noise pushes the next along its level lines.
  vec2 q = p - uFlow.xy;
  float turn = uFlow.z * exp(-dot(q, q) / (uMore.y * uMore.y)), cs = cos(turn), sn = sin(turn);
  q = mat2(cs, sn, -sn, cs) * q / uFlow.w;
  vec3 wa = noise(q * .9 + vec2(.0, -.11 * time));
  q += .5 * vec2(-wa.z, wa.y);
  vec3 wb = noise(q * 1.25 + vec2(.09 * time, 7.3));
  vec2 wave = wb.yz * .08 + wa.yz * .05;

  float nz = sqrt(max(.06, 1. - min(.94, dot(n + wave, n + wave) * .92)));
  float fres = pow(max(1e-4, 1. - nz), 2.2);
  float body = .46 + .20 * v.y + .95 * (wb.x - .5) + .35 * (wa.x - .5);
  float nm = mix(120., 745., clamp(body, 0., 1.)) + 240. * fres + m.z + 190. * bead;
  vec3 irid = film(nm, sqrt(1. - (1. - nz * nz) / 1.777));
  irid = mix(irid, irid * uTint.rgb * 1.5 + uTint.rgb * .10 * night, uTint.a);

  // Light: two windows (front and back of the bubble), a hot spot, a hairline and a faint line inside it.
  vec2 sun = vec2(-.62, -.78);
  float w1 = window(n + wave, sun), w2 = window(-n - wave, sun);
  float ndh = dot(vec3(n + wave * .3, nz), vec3(-.36, -.45, .817));
  float spot = smoothstep(.86, .95, ndh) * .55 + smoothstep(.95, .985, ndh) * .45;
  float inset = clamp(m.x * .05, 1.6 * px, 3.2);
  float hair = bell((rim + .6 * px) / (.8 * px + .15)), line = bell((rim + inset) / (inset * .7));
  float quiet = 1. - smoothstep(.6, 1.25, length((p - uQuiet.xy) / max(uQuiet.zw, 1.)));
  float rich = m.y;

  // Light page: pearl, coloured where the film is steep. Film takes light away here, so it needs a body of its own.
  float crescent = smoothstep(.06, .52 - .18 * rich, fres);
  vec3 c = mix(vec3(.96, .97, 1.), irid * .92 + vec3(.14, .16, .24), clamp(.08 + .30 * rich + fres, 0., 1.));
  c = mix(c, min(irid * 1.08 + vec3(.05, .04, .09), 1.), crescent * .8);
  c = mix(c, irid * .5 + vec3(.19, .20, .42), clamp(line * .52 + fres * fres * .3, 0., .8));
  c = mix(c, vec3(1.), clamp(spot * .95 + hair * .8, 0., .98));
  float a = clamp(.10 + .16 * rich + crescent * .55 + line * .5 + hair * .6 + spot * .8 + bead * .5, 0., .97) * (1. - .55 * quiet);
  vec4 day = vec4(c * a, a);

  // Dark page: nothing but added light. Alpha is the brightest channel, which makes it a screen blend.
  c = irid * (.05 + .05 * rich + (.8 + .5 * rich) * fres + (.35 + .35 * rich) * (w1 + .5 * w2) + line * .22 + bead * .6);
  c += vec3(spot * .08 + hair * (.12 + .5 * fres) + bead * .35);
  c *= 1. - .75 * quiet;
  a = clamp(max(c.r, max(c.g, c.b)), 0., 1.);

  fragColor = mix(under, mix(day, vec4(min(c, a), a), night), skin);
}

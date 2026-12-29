#version 460 core
precision highp float;
#include <flutter/runtime_effect.glsl>

// Soap film in one pass, without textures. After Soap Film UI, Copyright (c) 2026 Justin Finkelman, MIT licence.
// All lengths are logical pixels. The number in front is the index of the first float.
uniform vec4 uBase;     //  0 seconds, one device pixel, night 1 or day 0, foam 1: neighbours share walls
uniform vec4 uTint;     //  4 rgb, how much the rainbow leans to it
uniform vec4 uBody;     //  8 rgb of a filled bubble, how solid all of them are
uniform vec4 uPaper;    // 12 rgb of a clear bubble, strength of the shadow
uniform vec4 uLine;     // 16 rgb of the rim, star 1: all hang on the first shape, 0: each on the one before
uniform vec4 uFlow;     // 20 centre of the pattern, pixels per cell of noise, its turn
uniform vec4 uWave;     // 24 radius and strength of a ring wave, swirl, reach of the swirl
uniform vec4 uPop;      // 28 centre of the tear, its radius, seed
uniform vec4 uBox[8];   // 32 centre, half size
uniform vec4 uLook[8];  // 64 corner radius, glow, extra thickness in nm, reach for its partner
uniform vec4 uGive[8];  // 96 wobble along x and along the diagonal, calm for a label, fill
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
  return smoothstep(.34, .62, r) * smoothstep(.97, .80, r) * smoothstep(.40, .92, dot(n, l) / max(r, 1e-3));
}

void main() {
  vec2 p = FlutterFragCoord().xy;
  float time = uBase.x, px = uBase.y, night = uBase.z;

  // For each shape: distance, edge direction g, place inside it v, and m (depth, glow, extra nm, how round), k (calm,
  // fill). A shape first melts with its partner; the results lie side by side with a small fillet, so bubbles that only
  // happen to be near never stick together.
  float d = 1e5, shade = 1e3, d2 = 1e5, pe = 1e5;
  vec2 g = vec2(0.), v = vec2(0.), k = vec2(0.), g2 = vec2(0.), pn = vec2(0.), pw = vec2(0.), pk = vec2(0.);
  vec4 m = vec4(1.), pm = vec4(1.);
  for (int i = 0; i < 8; i++) {
    vec4 b = uBox[i], a = uLook[i], s = uGive[i];
    if (b.z > .5) {
      vec2 c = p - b.xy, q = abs(c) - b.zw + a.x, o = max(q, 0.), w = c / b.zw;
      float l = length(o), low = min(b.z, b.w);
      vec2 n = sign(c) * (l > 0. ? o / max(l, 1e-4) : step(q.yx, q));
      float e = min(max(q.x, q.y), 0.) + l - a.x - s.x * (n.x * n.x - n.y * n.y) - s.y * 2. * n.x * n.y;
      w *= sqrt(max(vec2(.1), 1. - .5 * w.yx * w.yx));
      w /= max(1., length(w));
      vec4 mm = vec4(low, a.yz, max(a.x / low, .1));
      vec2 kk = s.zw;
      // Its own slope, without a jump on its middle line, before it is mixed with that of another.
      float deep = clamp(1. + e / low, 0., 1.);
      w = mix(w, n * deep, smoothstep(1. - mm.w, 1., deep));
      float soft = min(18., low * .8), f = e / soft - dot(n, vec2(.05, .30)), j = clamp(.5 + f - shade, 0., 1.);
      shade = mix(f, shade, j) - .5 * j * (1. - j);

      float me = e, fillet = 1.;
      vec2 mn = n, mw = w, mk = kk;
      vec4 mt = mm;
      if (a.w > .5 && pe < 9e4) {
        float h = clamp(.5 + .5 * (e - pe) / a.w, 0., 1.), wide = smoothstep(-1.6 * a.w - 6., 1.6 * a.w + 6., e - pe);
        me = mix(e, pe, h) - a.w * h * (1. - h);
        mn = mix(n, pn, h);
        mw = mix(w, pw, wide);
        mt = mix(mm, pm, wide);
        mk = mix(kk, pk, wide);
        fillet += a.w * .4;
      }
      if (uLine.w < .5 || pe > 9e4) { pe = e; pn = n; pw = w; pm = mm; pk = kk; }

      if (uBase.w > .5) {
        if (me < d) { d2 = d; g2 = g; d = me; g = mn; v = mw; m = mt; k = mk; } else if (me < d2) { d2 = me; g2 = mn; }
      } else {
        float h = clamp(.5 + .5 * (me - d) / fillet, 0., 1.), wide = smoothstep(-2. * fillet, 2. * fillet, me - d);
        d = mix(me, d, h) - fillet * h * (1. - h);
        g = mix(mn, g, h);
        v = mix(mw, v, wide);
        m = mix(mt, m, wide);
        k = mix(mk, k, wide);
      }
    }
  }
  // Foam: where two bubbles press on each other stands a flat wall, and each is round up to it.
  if (uBase.w > .5) {
    float wall = (d - d2) * .5, r = 5., h = clamp(.5 + .5 * (wall - d) / r, 0., 1.) * smoothstep(-15., -5., wall);
    vec2 across = g - g2;
    d = mix(d, wall, h) + r * h * (1. - h);
    g = mix(g, across / max(length(across), 1e-3), h);
    v = mix(v, g, h * .6);
  }
  float steep = length(g);
  d /= max(steep, clamp(d * .2, .35, 1.));
  g /= sqrt(steep * steep + .02);
  // Nobody reads what tears.
  if (uPop.z > 0.) k.x *= .3;

  // The tear: a hole with an uneven edge that races outwards.
  float gone = 1e3;
  vec2 away = vec2(0.);
  if (uPop.z > 0.) {
    vec2 c = p - uPop.xy;
    float l = length(c);
    away = c / max(l, 1e-3);
    gone = l - uPop.z * (1. + .50 * noise(away * 1.6 + uPop.w).x + .16 * noise(away * 5.5 + uPop.z * .03).x);
  }

  // Outside there is only a soft shadow. Most pixels end here.
  float rim = max(d, -gone), skin = smoothstep(.75 * px, -.75 * px, rim);
  vec4 under = mix(vec4(uLine.rgb * .20, .20), vec4(uTint.rgb * .10, .03), night) * uPaper.a * smoothstep(1., -.25, shade) * smoothstep(0., 12., gone);
  if (skin <= 0.) { fragColor = under; return; }

  // Surface normal: a pillow inside, the true edge direction at the rim.
  float bead = exp(-max(gone, 0.) * .30), rho = clamp(1. + d / m.x, 0., 1.);
  vec2 n = mix(v, g * rho, smoothstep(max(.55, 1. - m.w), 1., rho)) - away * bead * .9;

  // The film flows: it is turned and wound up, then one noise pushes the next along its level lines.
  vec2 q = p - uFlow.xy;
  float far = length(q), wave = uWave.y * bell((far - uWave.x) / 9.);
  n += q / max(far, 1.) * wave * .75;
  float turn = uFlow.w + uWave.z * exp(-far * far / (uWave.w * uWave.w)), cs = cos(turn), sn = sin(turn);
  q = mat2(cs, sn, -sn, cs) * q / uFlow.z;
  vec3 wa = noise(q * .9 + vec2(.0, -.13 * time));
  q += .5 * vec2(-wa.z, wa.y);
  vec3 wb = noise(q * 1.25 + vec2(.11 * time, 7.3));
  vec2 tilt = wb.yz * .08 + wa.yz * .05;

  float nz = sqrt(max(.06, 1. - min(.94, dot(n + tilt, n + tilt) * .92)));
  float fres = pow(max(1e-4, 1. - nz), 2.2), glow = m.y, calm = k.x * smoothstep(.92, .5, rho);
  float nm = mix(120., 745., clamp(.46 + .20 * v.y + .95 * (wb.x - .5) + .35 * (wa.x - .5), 0., 1.)) + 240. * fres + m.z + 190. * bead + 160. * abs(wave);
  vec3 irid = film(nm, sqrt(1. - (1. - nz * nz) / 1.777));
  irid = mix(irid, uTint.rgb * (.35 + .9 * dot(irid, vec3(.3, .5, .2))), uTint.a);

  // Light: two windows (front and back of the bubble), a hot spot, a hairline and a line inside it.
  vec2 sun = vec2(-.62, -.78);
  float w1 = window(n + tilt, sun), w2 = window(-n - tilt, sun);
  float ndh = dot(vec3(n + tilt * .3, nz), vec3(-.36, -.45, .817));
  float spot = (smoothstep(.86, .95, ndh) * .55 + smoothstep(.95, .985, ndh) * .45) * (1. - .75 * calm);
  float inset = clamp(m.x * .055, 1.5, 3.2);
  float hair = bell((rim + .6 * px) / (.8 * px + .15)), line = bell((rim + inset) / (inset * .62));

  vec3 body = mix(uPaper.rgb, uBody.rgb, k.y), c;
  float a;
  if (night < .5) {
    // Light page: film takes light away here, so it gets a coloured rim that can be seen on white, and pearl inside.
    float crescent = smoothstep(.03, .42 - .16 * glow, fres) * (1. - .45 * calm);
    vec3 rich = min(irid * 1.04 + vec3(.02, .02, .06), 1.), edge = mix(uLine.rgb, irid * .55, .42);
    c = mix(body, body * (.62 + .55 * irid), (.30 + .5 * glow) * (1. - .62 * calm - .16 * calm * smoothstep(.9, 1., k.x)));
    c = mix(c, rich, clamp(crescent * (.80 + .1 * glow) + w2 * .3 * (1. - calm) + bead * .5 + abs(wave) * .5, 0., .9));
    c = mix(c, vec3(1.), clamp(spot * .92 + w1 * (.3 + .35 * glow), 0., .96));
    c = mix(c, edge, clamp(bell((rim + .75) / .95) * mix(.55, .92, smoothstep(5., 16., m.x)) + line * .22, 0., .95));
    a = clamp(max(uBody.a, k.y * .9) + .14 + .2 * glow + crescent * .55 + line * .4 + hair + spot * .8 + bead * .6, 0., 1.);
  } else {
    // Dark page: light on dark glass.
    float lit = 1. - .82 * calm;
    c = irid * (.06 + .07 * glow + (.95 + .5 * glow) * fres) * mix(1., lit, .8);
    c += irid * ((.32 + .36 * glow) * (w1 + .5 * w2) * lit + bead * .7 + line * .30 + abs(wave) * .55);
    c += vec3(spot * (.10 + .10 * glow) + hair * (.20 + .5 * fres) + w1 * .06 * lit + bead * .35);
    // Under a label it never gets so bright that the label could not be read.
    vec3 sum = body + c, luma = vec3(.2126, .7152, .0722);
    float base = dot(body * body, luma), all = dot(sum * sum, luma), most = k.x > .5 ? pow(mix(.115, .033, smoothstep(.9, 1., k.x)), smoothstep(1., .66, rho)) + abs(wave) * .5 : 9.;
    if (all > most) c *= clamp((most - base) / max(all - base, 1e-4), 0., 1.);
    float veil = max(uBody.a, k.y * .92);
    a = clamp(veil + (1. - veil) * max(c.r, max(c.g, c.b)), 0., 1.);
    c = min(body * veil + c, 1.) / max(a, 1e-3);
  }
  fragColor = mix(under, vec4(min(c, 1.) * a, a), skin);
}

#version 460 core
#include <flutter/runtime_effect.glsl>

precision highp float;

// «العصر»: deep burgundy velvet lying in large folds, and two lengths of a
// beige sheer winding around each other across it. Everything breathes slowly.
//
// Drawn from formulas only: no picture, no texture, no loop, so it runs the
// same in the browser (CanvasKit, WebGL 2) and on a phone (Impeller).
//
// The cloth lies in its own axes: u runs down the slope from the upper left to
// the lower right, v across it (+ = towards the lower left corner). Lengths
// are page heights.

uniform vec2 uSize;    // the page, in the units it is drawn in
uniform float uTime;   // seconds. Every speed below is a multiple of .01, so
                       // the clock may start over at 200 pi without a jump.
uniform vec3 uGround;  // the page's colour, met at the top edge (status bar)
uniform float uDots;   // screen dots in one of those units, for clean edges

out vec4 fragColor;

float hash(vec2 p) {
  p = fract(p * vec2(.1031, .1030));
  p += dot(p, p.yx + 33.33);
  return fract((p.x + p.y) * p.x);
}

float noise(vec2 p) {
  vec2 i = floor(p), f = fract(p);
  f = f * f * (3. - 2. * f);
  return mix(mix(hash(i), hash(i + vec2(1., 0.)), f.x),
             mix(hash(i + vec2(0., 1.)), hash(i + vec2(1., 1.)), f.x), f.y);
}

vec3 velvet(float l) {
  vec3 c = mix(vec3(.034, .008, .013), vec3(.200, .030, .050), smoothstep(0., .55, l));
  return mix(c, vec3(.445, .108, .134), smoothstep(.42, 1.15, l));
}

// One fold. It fills everything past its edge: d = how far past. Velvet is
// bright where it turns away (the edge) and on soft ridges that run along it,
// and nearly black between them. What lies behind gets its shadow.
// The cloth of a fold alone, [d] past its edge.
vec3 face(float d, float u, float seed, float glow, float nap) {
  float p = max(d, 0.);
  float wander = sin(u * 3.7 + seed * 2.3 - uTime * .11);
  float a = .5 + .5 * sin(p * (21. + 5. * wander) + seed + 1.1 * wander - uTime * .07);
  float b = .5 + .5 * sin(p * 47. + seed * 3. + 2.1 * sin(u * 5.3 + seed + uTime * .09));
  float catches = .62 + .38 * sin(u * 5.1 + seed * 1.7 - uTime * .19);
  float edge = smoothstep(-.003, .013, d) * exp(-p / .034);
  float l = edge * (.42 + .62 * glow) * catches
          + (a * a * a * .46 + b * b * b * .13) * exp(-p / .20) * smoothstep(.015, .09, d) * (.45 + glow * .75);
  return velvet(l * (.66 + .68 * nap));
}

vec3 fold(vec3 back, float d, float u, float seed, float glow, float nap, float aa) {
  back *= 1. - .66 * exp(-max(-d, 0.) / .032);
  return mix(back, face(d, u, seed, glow, nap), smoothstep(-aa, aa, d));
}

// A length of the sheer: t = -1 .. 1 across it, lit from above. It is folded
// over itself once: past the line f lies the part underneath.
vec4 sheer(float t, float u, float seed, float weave, float aa) {
  float sway = sin(u * 4.3 + seed - uTime * .23);
  float pleat = .5 + .5 * sin(t * 2.7 + seed + 1.2 * sway);
  float crease = abs(sin(t * 4.1 + seed * 2. + 1.7 * sin(u * 3.1 - uTime * .15) + .5 * sway));
  float l = .13 + .50 * pleat + .22 * sqrt(crease);
  float f = .12 + .50 * sin(u * 3.3 + seed * 2.6 - uTime * .13);
  float under = t - f;
  float below = smoothstep(-aa, aa, under);
  l *= 1. - below * (.20 + .50 * exp(-max(under, 0.) / .17));
  l += (1. - below) * .17 * exp(min(under, 0.) / .035);
  l *= 1. - .50 * smoothstep(.35, 1., t);
  l *= .82 + .36 * weave;
  l += .15 * smoothstep(.91 - aa, .97, abs(t)) * (.4 + .6 * pleat);
  vec3 c = mix(vec3(.092, .056, .046), vec3(.475, .380, .300), l);
  float there = 1. - smoothstep(1. - aa, 1. + aa, abs(t));
  return vec4(c, there * (.78 + .22 * pleat));
}

// The shadow a length drops on what is under it.
float shade(float t) { return 1. - .55 * (1. - smoothstep(.9, 1.9, abs(t))); }

// What lies behind the great folds: the plain cloth, two folds and the sheer.
vec3 behind(vec2 m, float u, float v, float swell, float nap, float aa) {
  // Two folds rising behind the sheer.
  float d1 = v + .175 - .10 * sin(u * 2.3 + .5 - uTime * .07) - swell * 1.3;
  float d2 = v + .060 - .055 * sin(u * 3.9 + 2.6 - uTime * .09) - swell;
  vec3 c;
  if (d2 >= aa) {
    c = face(d2, u, 4.4, .42, nap);
  } else {
    if (d1 >= aa) {
      c = face(d1, u, 2.1, .18, nap);
    } else {
      // The plain cloth behind: wide, hardly lit waves that lean the other way.
      float s1 = .5 + .5 * sin(m.x * 3.1 + m.y * 5.6 + .7 * sin(m.x * 2.3 - uTime * .09) + 3.6 - uTime * .06);
      c = fold(mix(vec3(.096, .025, .034), vec3(.220, .058, .066), s1 * s1 * s1),
               d1, u, 2.1, .18, nap, aa);
    }
    c = fold(c, d2, u, 4.4, .42, nap, aa);
  }

  // The sheer: two lengths that cross, each in turn on top.
  float turnU = 3.3 * u + .7 * sin(u * 2.2 + .4) + .55 - uTime * .03;
  float sweep = .018 * sin(u * 5.2 - uTime * .29) + .008 * sin(u * 10.7 - uTime * .38 + 2.);
  float open = .072 + .034 * u;
  float side = sin(turnU), over = cos(turnU);
  float mid = .055 + .03 * sin(u * 2.7 + 1.);
  float w1 = .060 + .030 * over * over + .016 * sin(u * 6.1 - uTime * .27);
  float w2 = .046 + .034 * over * over + .014 * sin(u * 7.3 + 2. - uTime * .21);
  // Measured straight across each length, however it leans.
  float lean = open * over * 3.3;
  float k = 1. / sqrt(1. + lean * lean);
  float t1 = (v - mid - open * side - sweep) * k / w1;
  float t2 = (v - mid + open * side - sweep * .6 - swell) * k / w2;
  // Away from both lengths and their shadows the cloth stays as it is.
  if (min(abs(t1), abs(t2)) >= max(1.9, 1. + aa / min(w1, w2))) return c;
  float weave = .5 * noise(vec2(u * 260., v * 62.)) + .5 * noise(vec2(u * 66., v * 270.));
  vec4 a1 = sheer(t1, u, .7, weave, aa / w1);
  vec4 a2 = sheer(t2, u, 2.9, weave, aa / w2);
  a2.rgb *= .82;
  vec3 x = mix(c * shade(t2), a2.rgb, a2.a);
  x = mix(x * shade(t1), a1.rgb, a1.a);
  vec3 y = mix(c * shade(t1), a1.rgb, a1.a);
  y = mix(y * shade(t2), a2.rgb, a2.a);
  return mix(x, y, smoothstep(-.12, .12, over));
}

void main() {
  vec2 at = FlutterFragCoord().xy;
  float wide = uSize.x / uSize.y;
  vec2 m = at / uSize.y;
  float aa = .9 / (uSize.y * uDots);

  // The slope goes with the page: steep on a phone, gentle on a tablet.
  float turn = mix(1.00, .47, smoothstep(.5, 1.4, wide));
  float cs = cos(turn), sn = sin(turn);
  vec2 o = vec2(m.x, m.y - .26);
  float u = o.x * cs + o.y * sn;
  float v = o.y * cs - o.x * sn;

  float nap = .6 * noise(vec2(u * 15., v * 31.) + vec2(.4 * sin(uTime * .05), 7.))
            + .4 * noise(vec2(u * 52., v * 78.));

  // A slow swell that runs down the whole cloth.
  float swell = .014 * sin(u * 4.1 - uTime * .25) + .007 * sin(u * 8.7 - uTime * .34 + 1.3);

  // The great folds in front, one over the other down to the corner: how far
  // past the edge of each this dot is. Well past an edge (aa) that fold covers
  // all that lies behind it, so nothing behind is worked out at all. The
  // picture is the same, the work is much less.
  float d3 = v - .185 - .060 * sin(u * 3.4 + 4.2 - uTime * .08) - swell * 1.2;
  float d4 = v - .315 - .055 * sin(u * 4.3 + 1.1 - uTime * .10) - swell * .9;
  float d5 = v - .440 - .060 * sin(u * 3.1 + 2.9 - uTime * .07) - swell;

  vec3 c;
  if (d5 >= aa) {
    c = face(d5, u, 3.3, .90, nap);
  } else {
    if (d4 >= aa) {
      c = face(d4, u, 5.3, .70, nap);
    } else {
      if (d3 >= aa) {
        c = face(d3, u, 1.2, .85, nap);
      } else {
        c = fold(behind(m, u, v, swell, nap, aa), d3, u, 1.2, .85, nap, aa);
      }
      c = fold(c, d4, u, 5.3, .70, nap, aa);
    }
    c = fold(c, d5, u, 3.3, .90, nap, aa);
  }

  // Restful: dimmer at the top, where the titles stand, and the page's own
  // colour at the very edge. A breath of grain keeps the dark from banding.
  c *= mix(.60, 1., smoothstep(.06, .34, m.y));
  c = mix(uGround, c, smoothstep(-.02, .17, m.y));
  c += (hash(at) - .5) / 190.;
  fragColor = vec4(c, 1.);
}

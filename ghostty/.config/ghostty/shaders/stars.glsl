// Starfield background shader for Ghostty.
// Stars drift toward the viewer in layers and show through dark parts of the
// terminal. Meant for a translucent window (background-opacity < 1).
//
// Usage, in ~/.config/ghostty/config:
//   custom-shader = shaders/stars.glsl

// ─────────────── tweakables ───────────────
// transparent background
const bool transparent = true;
// terminal contents luminance threshold to be considered background (0.0 to 1.0)
const float threshold = 0.15;
// seconds for one layer to travel from far to near. HIGHER = SLOWER
const float cycleTime = 81.;
// divisions of grid. Lower = fewer but larger/brighter stars
const float repeats = 30.;
// number of layers (depth steps). This is the main cost per pixel: every
// layer is one loop iteration. Fewer layers = less GPU work, but more popping.
const float layers = 8.;
// fraction of grid cells that actually contain a star (0.0 to 1.0). LOWER = SPARSER
const float density = 0.08;
// star tightness. Higher = smaller, dimmer points
const float starSize = 280.;
// radius of a star's glow, in grid cells (above 0, below 0.5). The glow fades to
// exactly zero at this distance, and stars are placed at least this far from
// their cell's edges, so a cell boundary never cuts the glow off.
const float glowRadius = 0.1;
// ──────────────────────────────────────────

// star colours
const vec3 blue = vec3(51., 64., 195.) / 255.;
const vec3 cyan = vec3(117., 250., 254.) / 255.;
const vec3 white = vec3(255., 255., 255.) / 255.;
const vec3 yellow = vec3(251., 245., 44.) / 255.;
const vec3 red = vec3(247., 2., 20.) / 255.;

float luminance(vec3 color) {
    return dot(color, vec3(0.2126, 0.7152, 0.0722));
}

// spectrum function
vec3 spectrum(vec2 pos) {
    pos.x *= 4.;
    vec3 outCol = vec3(0);
    if (pos.x > 0.) {
        outCol = mix(blue, cyan, fract(pos.x));
    }
    if (pos.x > 1.) {
        outCol = mix(cyan, white, fract(pos.x));
    }
    if (pos.x > 2.) {
        outCol = mix(white, yellow, fract(pos.x));
    }
    if (pos.x > 3.) {
        outCol = mix(yellow, red, fract(pos.x));
    }
    return 1. - (pos.y * (1. - outCol));
}

float N21(vec2 p) {
    p = fract(p * vec2(233.34, 851.73));
    p += dot(p, p + 23.45);
    return fract(p.x * p.y);
}

vec2 N22(vec2 p) {
    float n = N21(p);
    return vec2(n, N21(p + n));
}

// gp:     pixel position relative to the screen centre, already in grid units
// centre: the screen centre in grid units
// t:      -iTime / cycleTime
vec3 stars(vec2 gp, vec2 centre, float t, float offset) {
    // offset / layers keeps the layers evenly spread through the cycle.
    float timeScale = t - offset / layers;
    float trans = fract(timeScale);
    float newRnd = floor(timeScale);

    // Zoom around the centre, in grid units
    vec2 uv = gp * trans + centre;

    // Get position
    vec2 ipos = floor(uv);

    // Thin out the field: leave most cells empty
    if (N21(ipos + vec2(newRnd * 37.7, offset * 91.3 + 5.1)) > density) {
        return vec3(0.);
    }

    // Random position, kept glowRadius away from the cell's edges
    vec2 rndXY = N22(newRnd + ipos * (offset + 1.)) * (1. - 2. * glowRadius) + glowRadius;
    vec2 d = rndXY - fract(uv);
    float d2 = dot(d, d);
    const float r2 = glowRadius * glowRadius;
    if (d2 >= r2) {
        return vec3(0.);
    }

    float rndSize = N21(ipos) * 100. + starSize;
    // Same 1/r^2 falloff as before, multiplied by a window that reaches
    // zero at glowRadius
    float w = 1. - d2 / r2;
    float sparkle = w * w / (d2 * rndSize * rndSize);

    // Fade in from the far distance
    float fade = 1. - smoothstep(0.8, 1., trans);

    return spectrum(fract(rndXY * newRnd * ipos)) * (sparkle * fade);
}

void mainImage(out vec4 fragColor, in vec2 fragCoord)
{
    // Normalized pixel coordinates (from 0 to 1)
    vec2 uv = fragCoord / iResolution.xy;

    // Sample the terminal screen texture including alpha channel
    vec4 terminalColor = texture(iChannel0, uv);

    // Text and other bright content is shown unchanged, so skip the star
    // field for those pixels.
    if (luminance(terminalColor.rgb) >= threshold) {
        fragColor = terminalColor;
        return;
    }

    // Square aspect ratio and grid size, computed once instead of per layer
    vec2 gridScale = vec2(iResolution.x / iResolution.y, 1.) * repeats;
    vec2 gp = (uv - 0.5) * gridScale;
    vec2 centre = 0.5 * gridScale;
    float t = -iTime / cycleTime;

    vec3 col = vec3(0.);
    for (float i = 0.; i < layers; i++) {
        col += stars(gp, centre, t, i);
    }

    if (transparent) {
        col += terminalColor.rgb;
    }

    // Apply terminal's alpha to control overall opacity
    fragColor = vec4(col, terminalColor.a);
}

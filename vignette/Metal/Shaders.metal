//
//  Shaders.metal
//  vignette
//
//  Premultiplied output: float4(rgb * a, a).
//  CRT presets (2–4) share one “CRT face” path: barrel + edge warping, glass falloff, chroma beams, scanlines, grille.
//
//  Dither: packed Bayer pattern after moni-dz (CC BY-NC-SA 4.0) — applied to procedural RGB only.
//  Glitch: RGB split + Oklab glow inspired by kalgynirae (Ghostty passable glow) & Shadertoy CA demos — procedural, no framebuffer sampling.
//

#include <metal_stdlib>
using namespace metal;

struct Uniforms {
    float time;
    float intensity;
    float speed;
    uint effectIndex;
    float2 resolution;
    float2 pad;
};

struct VertexOut {
    float4 position [[position]];
    float2 uv;
};

vertex VertexOut vignette_vertex(uint vid [[vertex_id]]) {
    float2 positions[3] = {
        float2(-1.0, -1.0),
        float2( 3.0, -1.0),
        float2(-1.0,  3.0)
    };
    VertexOut out;
    out.position = float4(positions[vid], 0.0, 1.0);
    float2 uv = positions[vid] * 0.5 + 0.5;
    uv.y = 1.0 - uv.y;
    out.uv = uv;
    return out;
}

/// 90s-style CRT face UV: strong barrel + corner “pillow” so distortion reads at the edges.
static float2 crt_face_uv(float2 uv) {
    float2 c = uv * 2.0 - 1.0;
    float r2 = dot(c, c);
    float rp = sqrt(r2);
    c *= 1.0 + r2 * 0.21;
    float warp = pow(abs(c.x * c.y), 1.18);
    c *= 1.0 + warp * 0.07 * (1.15 + rp);
    return saturate(c * 0.5 + 0.5);
}

/// Curved-glass shadow + crushed corners (tube darker toward bezel).
static float crt_glass_falloff(float2 o, float r) {
    float shadow = saturate(1.0 - pow(r, 1.7) * 1.22);
    float corner = saturate(1.0 - pow(abs(o.x * o.y) * 4.2, 0.72) * 1.1);
    return shadow * mix(0.74, 1.0, corner);
}

/// Subtle horizontal bowing at edges (scanline shimmer moves more near rim).
static float crt_edge_rolling(float2 uvc, float resY, float t) {
    float r = length(uvc - 0.5);
    return 1.0 + 0.14 * sin(t * 2.4 + uvc.y * resY * 0.35) * smoothstep(0.22, 0.95, r);
}

static float vignette_color(float2 uv) {
    float2 o = uv - 0.5;
    float d = dot(o, o);
    return saturate(1.0 - d * 2.05);
}

static float vignette_alpha_uniform(float2 uv) {
    float2 o = uv - 0.5;
    float d = dot(o, o);
    return mix(0.90, 1.0, saturate(1.0 - d * 1.35));
}

static float scanline_mask(float2 uv, float resolution_y, float t, float speed, float depth) {
    float y = uv.y * resolution_y * 0.92 + t * speed * 16.0;
    float s = abs(sin(y * 3.14159265));
    float trough = 1.0 - depth;
    return mix(trough, 1.0, smoothstep(0.08, 0.5, s));
}

static float aperture_grille(float2 px) {
    float m = fmod(px.x, 3.0);
    if (m < 1.0) return 1.18;
    if (m < 2.0) return 0.82;
    return 1.02;
}

static float chroma_rgb(float x, float t, float phase) {
    return 0.65 + 0.35 * sin(t * 2.8 + x * phase);
}

static float flicker(float t, float2 uv) {
    return 0.88 + 0.12 * sin(t * 52.0 + uv.x * 140.0);
}

static float3 tone_amber(float3 c, float amount) {
    float3 amb = float3(1.0, 0.58, 0.22);
    return mix(c, c * amb + float3(0.18, 0.08, 0.0), amount);
}

static float3 tone_sepia(float3 c, float amount) {
    float3 sep = float3(1.12, 0.95, 0.68);
    return mix(c, c * sep, amount);
}

static float3 tone_matrix(float3 c, float amount) {
    float3 g = float3(0.22, 1.15, 0.38);
    return mix(c, c * g + float3(0.0, 0.12, 0.03), amount);
}

static float intensity_boost(float i) {
    float x = saturate(i);
    return x * (0.72 + 0.28 * x);
}

static float hash21(float2 p) {
    return fract(sin(dot(p, float2(127.1, 311.7))) * 43758.5453123);
}


// Packed 4×4 Bayer pattern (bit layout) — after moni-dz, CC BY-NC-SA 4.0
// https://github.com/moni-dz — adapted for MSL (no texture; procedural “color” only).
constant uint kBayerPacked[4] = {
    0x0514u, 0xC4E6u, 0x3B19u, 0xF7D5u
};

// Neighbor offsets for Oklab glow (subset of kalgynirae Ghostty / Shadertoy-style list).
constant float3 kGlowSamples[8] = {
    float3(0.1693761725038636f, 0.9855514761735895f, 1.0f),
    float3(-1.333070830962943f, 0.4721463328627773f, 0.7071067811865475f),
    float3(-0.8464394909806497f, -1.51113870578065f, 0.5773502691896258f),
    float3(1.554155680728463f, -1.2588090085709776f, 0.5f),
    float3(1.681364377589461f, 1.4741145918052656f, 0.4472135954999579f),
    float3(-1.2795157692199817f, 2.088741103228784f, 0.4082482904638631f),
    float3(-2.4575847530631187f, -0.9799373355024756f, 0.3779644730092272f),
    float3(0.5874641440200847f, -2.7667464429345077f, 0.35355339059327373f)
};

static float bayer_packed_threshold(int x, int y) {
    int ix = x & 3;
    int iy = y & 3;
    uint row = kBayerPacked[iy];
    uint nibble = (row >> (ix * 4)) & 0xFu;
    return float(nibble) * (1.0 / 16.0);
}

static float srgb_channel_to_linear(float x) {
    if (x >= 0.04045f) {
        return pow((x + 0.055f) / 1.055f, 2.4f);
    }
    return x / 12.92f;
}

static float linear_to_srgb_channel(float x) {
    if (x >= 0.0031308f) {
        return 1.055f * pow(x, 1.0f / 2.4f) - 0.055f;
    }
    return 12.92f * x;
}

/// Display sRGB [0,1] → Oklab (Björn Ottosson), for glow / perceptual grading.
static float4 oklab_from_display_rgb(float4 rgb) {
    float3 c = float3(srgb_channel_to_linear(rgb.r), srgb_channel_to_linear(rgb.g), srgb_channel_to_linear(rgb.b));
    float l = 0.4122214708f * c.r + 0.5363325363f * c.g + 0.0514459929f * c.b;
    float m = 0.2119034982f * c.r + 0.6806995451f * c.g + 0.1073969566f * c.b;
    float s = 0.0883024619f * c.r + 0.2817188376f * c.g + 0.6299787005f * c.b;
    float l_ = pow(l, 1.0f / 3.0f);
    float m_ = pow(m, 1.0f / 3.0f);
    float s_ = pow(s, 1.0f / 3.0f);
    return float4(
        0.2104542553f * l_ + 0.7936177850f * m_ - 0.0040720468f * s_,
        1.9779984951f * l_ - 2.4285922050f * m_ + 0.4505937099f * s_,
        0.0259040371f * l_ + 0.7827717662f * m_ - 0.8086757660f * s_,
        rgb.a
    );
}

static float4 display_rgb_from_oklab(float4 oklab) {
    float3 c = oklab.rgb;
    float l_ = c.r + 0.3963377774f * c.g + 0.2158037573f * c.b;
    float m_ = c.r - 0.1055613458f * c.g - 0.0638541728f * c.b;
    float s_ = c.r - 0.0894841775f * c.g - 1.2914855480f * c.b;
    float l = l_ * l_ * l_;
    float m = m_ * m_;
    float s = s_ * s_;
    float3 linear_srgb = float3(
        4.0767416621f * l - 3.3077115913f * m + 0.2309699292f * s,
        -1.2684380046f * l + 2.6097574011f * m - 0.3413193965f * s,
        -0.0041960863f * l - 0.7034186147f * m + 1.7076147010f * s
    );
    return float4(
        clamp(linear_to_srgb_channel(linear_srgb.r), 0.0f, 1.0f),
        clamp(linear_to_srgb_channel(linear_srgb.g), 0.0f, 1.0f),
        clamp(linear_to_srgb_channel(linear_srgb.b), 0.0f, 1.0f),
        oklab.a
    );
}

/// RGB split amount — product of sines (NickWest / Shadertoy-style variation), inspired by Ghostty passable glow path.
static float glitch_rgb_offset_amount(float tm) {
    float amount = 1.0f;
    float p0 = 6.0f, p1 = 16.0f, p2 = 19.0f, p3 = 27.0f;
    amount *= 1.0f + 0.5f * sin(tm * p0);
    amount *= 1.0f + 0.5f * sin(tm * p1);
    amount *= 1.0f + 0.5f * sin(tm * p2);
    amount *= 1.0f + 0.5f * sin(tm * p3);
    return amount * p3;
}

/// Full‑spectrum IQ cosine palette — covers the entire rainbow (no cool bias).
/// `h` is a hue parameter; shifts give magenta / cyan / green / yellow / orange zones.
static float3 glitch_palette(float h) {
    float3 a = float3(0.55f, 0.50f, 0.55f);
    float3 b = float3(0.50f, 0.55f, 0.50f);
    float3 c = float3(1.00f, 1.00f, 1.00f);
    float3 d = float3(0.00f, 0.33f, 0.67f);
    float3 col = a + b * cos(6.28318f * (c * h + d));
    return saturate(col);
}

/// A single "glitch event": a rectangular burst at a random screen location, fires briefly, then disappears.
/// Returns premultiplied RGB color + coverage alpha. Outside the event's rectangle / time window, returns 0.
///
/// Each event has independent period + phase, so bursts overlap asynchronously across the screen — giving
/// the "every now and then" feel with variable sizes and positions (per the user's reference image).
static float4 glitch_event(float2 uv, float2 res, float tm, int idx) {
    float fi = float(idx);

    /// Each event has its own repeat period (0.9–2.7s) and phase offset so they don't all fire in sync.
    float period = 0.9f + fract(sin(fi * 7.31f) * 3.17f) * 1.80f;
    float offset = fract(sin(fi * 13.73f) * 9.13f) * period;
    float phased = tm + offset;
    float localT = fmod(phased, period);
    float slot   = floor(phased / period) + fi * 71.0f;

    /// Burst envelope — short, violent. 80–280 ms of visibility per period.
    float dur = 0.08f + fract(sin(slot * 2.13f) * 4.71f) * 0.20f;
    if (localT > dur) {
        return float4(0.0f);
    }
    float k = localT / dur;
    float env = max(0.0f, 1.0f - (2.0f * k - 1.0f) * (2.0f * k - 1.0f));

    /// Event rectangle: position + dimensions hashed per slot. Mostly wide & thin (VHS tear feel),
    /// with some chance of a taller square-ish block. Every burst picks fresh numbers.
    float cx = fract(sin(slot * 17.31f) * 4321.13f);
    float cy = fract(sin(slot * 91.73f) * 3217.57f);
    /// Width is strongly variable: tiny thin slices → wide sprawling bars.
    float w  = 0.06f + fract(sin(slot * 5.71f) * 2.31f) * 0.55f;
    /// Height: usually thin (single band), occasionally chunky.
    float hRand = fract(sin(slot * 3.31f) * 1.73f);
    float h  = mix(0.005f, 0.035f, hRand);
    if (hRand > 0.86f) {
        h = mix(0.08f, 0.22f, fract(hRand * 7.1f));
    }

    /// Local coordinates inside the rectangle, in [-1, 1] per axis.
    float2 d = (uv - float2(cx, cy)) / float2(w, h);
    float rx = abs(d.x);
    float ry = abs(d.y);
    if (rx >= 1.0f || ry >= 1.0f) {
        return float4(0.0f);
    }
    /// Soft edges so bursts don't look like pasted rectangles.
    float patch = (1.0f - smoothstep(0.82f, 1.0f, rx))
                * (1.0f - smoothstep(0.78f, 1.0f, ry));

    /// Per‑event RGB split magnitude — large, violent shifts.
    float sp    = fract(sin(slot * 23.97f) * 7.13f);
    float shift = 0.22f + 0.38f * sp;
    /// Direction alternates so some bursts tear left, others right.
    float dir = (fract(sin(slot * 3.71f) * 17.0f) > 0.5f) ? 1.0f : -1.0f;
    shift *= dir;

    /// Three offset "ghost" rectangles, each colored like a classic RGB‑split channel.
    /// (Matches the photoshop‑glitch reference: magenta + green + cyan fringes around a bright slice.)
    float gMag = step(abs(d.x - shift * 1.0f),  1.0f) * step(ry, 1.0f);           // shifted right  → magenta
    float gGrn = step(abs(d.x + shift * 1.0f),  1.0f) * step(ry, 1.0f);           // shifted left   → green
    float gCyn = step(abs(d.x - shift * 0.35f), 1.0f) * step(ry, 1.0f);           // near-center    → cyan

    /// Inner texture so the slice doesn't look like a flat rectangle: fast horizontal stripes + data noise.
    float stripe = 0.70f + 0.30f * sin(d.x * 22.0f + slot * 2.3f + localT * 60.0f);
    float hnoise = step(0.28f, fract(sin(floor(d.x * 46.0f) * 13.71f + slot) * 91.37f));
    float detail = stripe * mix(0.55f, 1.0f, hnoise);

    /// Accumulate the three channel ghosts in additive fashion. Overlapping zones saturate to white.
    float3 col = float3(0.0f);
    col += float3(1.00f, 0.10f, 0.95f) * gMag;  // magenta
    col += float3(0.18f, 1.00f, 0.28f) * gGrn;  // green
    col += float3(0.22f, 0.95f, 1.00f) * gCyn * 0.75f; // cyan
    col *= detail;
    col *= env * patch;

    float a = max(max(col.r, col.g), col.b);
    return float4(saturate(col), saturate(a));
}

struct CRTNightOut {
    float3 color;
    float alpha;
};

/// Shared CRT “night base” (same structure as crtColor): phosphor beam × tint × glass × scanlines.
static CRTNightOut crt_night_layer(
    float2 uv0,
    float2 res,
    float resY,
    float t,
    float3 phosphorTint,
    float3 tintAmberStyle,
    float vigC,
    float vigA,
    float I
) {
    CRTNightOut out;
    float2 uvc = crt_face_uv(uv0);
    float2 o = uvc - 0.5;
    float r = length(o);
    float glass = crt_glass_falloff(o, r);
    float edgeAber = r * r * 3.2;

    float sl = scanline_mask(uvc, resY, t, 1.05, 0.58);
    float ag = aperture_grille(uvc * res);
    float roll = crt_edge_rolling(uvc, resY, t);

    float cg = chroma_rgb(o.x * 80.0, t, 28.0);
    float cb = chroma_rgb(o.x * 80.0 + 1.2 + edgeAber, t, 28.0);
    float cr = chroma_rgb(o.x * 80.0 - 1.2 - edgeAber, t, 28.0);
    float3 beam = float3(cr, cg, cb);

    out.color = beam * phosphorTint * 0.58;
    out.color += float3(0.12, 0.10, 0.16) * sin(t * 2.2 + o.x * 34.0) * 0.5;
    out.color = out.color * tintAmberStyle;
    out.color *= sl * ag * glass * roll;
    out.color *= (0.55 + 0.45 * vigC);
    out.color *= (0.88 + 0.12 * sin(uv0.y * resY * 0.28));
    out.color *= flicker(t, uv0);

    out.alpha = I * vigA * 0.90 * (0.75 + 0.25 * sl);
    return out;
}

/// effectIndex: see ShaderEffect in Swift — keep in sync.
fragment float4 vignette_fragment(
    VertexOut in [[stage_in]],
    constant Uniforms &u [[buffer(0)]]
) {
    float2 uv0 = in.uv;
    float t = u.time * u.speed;
    float vigC = vignette_color(uv0);
    float vigA = vignette_alpha_uniform(uv0);
    float I = intensity_boost(saturate(u.intensity));
    float resY = max(u.resolution.y, 1.0);
    float2 res = max(u.resolution, float2(1.0, 1.0));

    float3 color = float3(0.0, 0.0, 0.0);
    float alpha = 0.0;

    switch (u.effectIndex) {
        case 0u: { // vignetteGradient
            float3 base = float3(0.05, 0.09, 0.22);
            float2 centered = uv0 - 0.5;
            float3 grad = mix(
                float3(0.12, 0.02, 0.28),
                float3(0.02, 0.20, 0.38),
                uv0.x + sin(t * 0.7) * 0.08
            );
            color = (base + grad * 0.95) * saturate(1.0 - dot(centered, centered) * 1.85);
            color += float3(0.10, 0.14, 0.22) * sin(t + uv0.x * 6.0) * 0.45 * vigC;
            color *= vigC;
            alpha = I * vigA * 0.94;
            break;
        }
        case 1u: { // amberNight90s (simple warm layer — not full CRT face)
            float3 amb = float3(0.72, 0.42, 0.12);
            float pulse = 0.55 + 0.45 * sin(t * 0.95 + uv0.x * 2.2);
            color = amb * (0.72 + pulse * 0.28);
            float sl = scanline_mask(uv0, resY, t, 0.42, 0.42);
            color *= sl;
            color *= flicker(t, uv0);
            color *= (0.72 + 0.28 * vigC);
            alpha = I * vigA * 0.92;
            break;
        }
        case 2u: { // crtColor — cool night phosphor (baseline for 3 & 4)
            float3 cool = float3(0.55, 0.58, 0.62);
            float3 white = float3(1.0, 1.0, 1.0);
            CRTNightOut o = crt_night_layer(uv0, res, resY, t, cool, white, vigC, vigA, I);
            color = o.color;
            alpha = o.alpha;
            break;
        }
        case 3u: { // crtAmberNight — same CRT base + warm amber phosphor (like night CRT, amber cast)
            float3 warmGrey = float3(0.62, 0.54, 0.42);
            float3 amber = float3(1.05, 0.78, 0.42);
            CRTNightOut o = crt_night_layer(uv0, res, resY, t, warmGrey, amber, vigC, vigA, I);
            color = tone_amber(o.color, 0.35);
            alpha = o.alpha;
            break;
        }
        case 4u: { // matrixTerminal — same CRT base + green phosphor
            float3 gPhos = float3(0.42, 0.72, 0.48);
            float3 greenLift = float3(0.55, 1.0, 0.58);
            CRTNightOut o = crt_night_layer(uv0, res, resY, t, gPhos, greenLift, vigC, vigA, I);
            color = tone_matrix(o.color, 0.42);
            color += float3(0.0, 0.04, 0.02) * sin(t * 4.2 + uv0.x * 38.0) * 0.25;
            alpha = o.alpha;
            break;
        }
        case 5u: { // sepiaFilm
            float3 base = float3(0.38, 0.28, 0.16);
            float2 c = uv0 - 0.5;
            color = base * (0.75 + 0.25 * sin(t * 0.45 + c.x * 4.2));
            color = tone_sepia(color, 0.95);
            color *= vigC;
            alpha = I * vigA * 0.90;
            break;
        }
        case 6u: { // coolNightDim
            float3 cool = float3(0.10, 0.14, 0.26);
            float3 warm = float3(0.22, 0.20, 0.16);
            color = mix(cool, warm, 0.45 + 0.25 * sin(t * 0.55));
            color *= vigC * (0.92 - (uv0.y - 0.5) * 0.08);
            alpha = I * vigA * 0.88;
            break;
        }
        case 7u: { // orderedDither — packed Bayer (moni-dz) + 2-level posterize on procedural RGB
            float2 px = uv0 * res;
            int ix = int(floor(px.x));
            int iy = int(floor(px.y));
            float th = bayer_packed_threshold(ix, iy);
            float3 src = float3(
                0.38f + 0.32f * sin(t * 0.7f + uv0.x * 5.1f) + 0.08f * sin(uv0.y * resY * 0.02f),
                0.35f + 0.33f * sin(t * 0.85f + uv0.y * 4.5f),
                0.42f + 0.28f * sin(t * 0.6f + (uv0.x + uv0.y) * 3.2f)
            );
            src = saturate(src) * (0.55f + 0.45f * vigC);
            src *= float3(0.92f, 0.95f, 1.05f);
            const float LEVELS = 2.0;
            const float INV_LEVELS = 1.0 / LEVELS;
            color = floor(src * LEVELS + float3(th)) * INV_LEVELS;
            color = saturate(color);
            alpha = I * vigA * 0.88;
            break;
        }
        case 8u: { // glitchCool — intermittent violent RGB‑split bursts at random screen locations
            float sp = max(u.speed, 0.12f);
            float tnm = t * sp;

            /// Accumulate contributions from several asynchronous events. Each event is a short,
            /// localized rectangle of RGB‑split color that fires on its own period — so the screen
            /// is mostly empty, and bursts appear "every now and then" in variable sizes / positions.
            const int kEventCount = 9;
            float3 accumCol = float3(0.0f);
            float accumA    = 0.0f;
            for (int i = 0; i < kEventCount; i++) {
                float4 ev = glitch_event(uv0, res, tnm, i);
                /// "Over" compositing so overlapping bursts stack without blowing out to flat white.
                float a = ev.a * (1.0f - accumA);
                accumCol += ev.rgb * (1.0f - accumA);
                accumA   += a;
                if (accumA >= 0.995f) {
                    break;
                }
            }

            /// Gentle vignette shaping on the burst color (doesn't affect where bursts appear).
            color = saturate(accumCol * (0.85f + 0.15f * vigC));

            /// Alpha is driven entirely by event coverage — between bursts the overlay is fully transparent.
            alpha = I * vigA * accumA;
            break;
        }
        case 9u: { // filmGrain — dense organic speckle; most pixels transparent, a fraction push bright/dark
            ///
            /// **Pitfall (fixed):** Averaging several `hash` samples into one value collapses the
            /// distribution toward 0.5, so the signed value almost never reached the “tail”
            /// smoothsteps — the overlay looked like nothing was happening. The **driver** for
            /// whether a pixel is a speck must keep full [0, 1] variance (single hash per axis).
            ///
            /// Coarse octaves are applied as **mild multiplicative/ringing modulation** on top of
            /// that, so you still get clumps without killing contrast.
            ///
            float2 px = floor(uv0 * res) + float2(0.5f);
            float2 tm = float2(t * 53.0f, t * 37.0f);

            /// Core: one uniform sample per display pixel (full [‑1, 1] spread).
            float nCore = hash21(px + tm);
            float v = nCore * 2.0f - 1.0f;
            /// Coarse layers **multiply** the core sample (signed) — *never* `saturate` a signed
            /// value (that would erase all dark grain by clamping negatives to 0).
            float c1 = hash21(floor(px * 0.5f) + tm * 0.73f) * 2.0f - 1.0f;
            float c2 = hash21(floor(px * 0.25f) + tm * 0.41f) * 2.0f - 1.0f;
            float wobble = 0.90f + 0.10f * (c1 * c2);
            v = clamp(v * wobble, -1.0f, 1.0f);

            /// Softer than a harsh power law so “mid” random values still develop visible speckles.
            float vSharp = sign(v) * pow(max(abs(v), 1.0e-4f), 1.45f);
            /// Intensity widens the band (low I = sparser, high I = denser) — so the slider is felt.
            float k = 0.55f + 0.50f * I;
            vSharp *= k;

            const float darkThresh   = 0.10f;
            const float brightThresh = 0.32f;
            float darkAmt   = smoothstep(darkThresh,   darkThresh   + 0.32f, -vSharp);
            float brightAmt = smoothstep(brightThresh, brightThresh + 0.22f,  vSharp);

            float3 darkSpeckle   = float3(0.04f, 0.04f, 0.06f);
            float3 brightSpeckle = float3(1.00f, 0.98f, 0.94f);

            float speckA = saturate(darkAmt * 0.90f + brightAmt * 0.78f);
            color = (brightAmt > 0.001f) ? brightSpeckle : darkSpeckle;
            /// Small chroma noise on the dark speck (reference: subtle R/B in shadow grain).
            color = mix(color, color * float3(0.90f, 0.95f, 1.12f), darkAmt * 0.35f);
            /// Corners: slightly more grain; intensity already scales the driver.
            speckA *= (0.90f + 0.10f * (1.0f - vigC));
            alpha = I * vigA * speckA;
            break;
        }
        default: {
            color = float3(0.12, 0.12, 0.18) * vigC;
            alpha = I * vigA * 0.85;
            break;
        }
    }

    color = saturate(color);
    alpha = saturate(alpha);
    return float4(color * alpha, alpha);
}

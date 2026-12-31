#include <metal_stdlib>
using namespace metal;

// MARK: - Helpers

inline float hash21(float2 p) {
    p = fract(p * float2(123.34f, 456.21f));
    p += dot(p, p + 45.32f);
    return fract(p.x * p.y);
}

inline float3 toSafeRGB(half4 c) {
    float a = max(float(c.a), 0.001f);
    return clamp(float3(c.rgb) / a, 0.0f, 1.0f);
}

// MARK: - Fluid Album Aura Backdrop (Apple Music Lyrics Inspired)

[[ stitchable ]] half4 albumAura(
    float2 position,
    half4 currentColor,
    float2 size,
    float time,
    half4 color0,
    half4 color1,
    half4 color2,
    half4 color3,
    float dimAmount
) {
    (void)currentColor;
    float2 safeSize = max(size, float2(1.0f));
    float2 uv = position / safeSize;
    float aspect = safeSize.x / safeSize.y;
    float2 p = (uv - 0.5f) * float2(aspect, 1.0f);

    float3 c0 = toSafeRGB(color0);
    float3 c1 = toSafeRGB(color1);
    float3 c2 = toSafeRGB(color2);
    float3 c3 = toSafeRGB(color3);

    // Calm organic pacing suited for 20-30 fps fullscreen playback.
    float t = time * 0.14f;

    // Two-stage smooth fluid domain warp (silky curling currents without grid noise).
    float2 q = float2(
        sin(p.y * 2.15f + t * 1.15f) + cos(p.x * 1.65f - t * 0.82f),
        cos(p.x * 2.05f - t * 0.96f) + sin(p.y * 1.55f + t * 0.74f)
    ) * 0.34f;

    float2 r = float2(
        sin((p.y + q.y) * 2.65f - t * 0.78f + 1.7f) + cos((p.x + q.x) * 2.10f + t * 0.62f),
        cos((p.x + q.x) * 2.45f + t * 0.88f + 0.9f) + sin((p.y + q.y) * 1.95f - t * 0.66f)
    ) * 0.22f;

    float2 w = p + q * 0.62f + r * 0.58f;

    // Four softly drifting color lobes spread proportionally across the widescreen canvas.
    float spreadX = 0.28f * aspect;
    float2 a0 = float2(sin(t * 0.72f) * spreadX,              cos(t * 0.58f) * 0.32f);
    float2 a1 = float2(cos(t * 0.64f + 2.1f) * spreadX,       sin(t * 0.80f + 1.0f) * 0.36f);
    float2 a2 = float2(sin(t * 0.52f + 4.2f) * spreadX * 0.9f, cos(t * 0.69f + 3.4f) * 0.34f);
    float2 a3 = float2(cos(t * 0.77f + 5.0f) * spreadX * 0.95f, sin(t * 0.55f + 4.7f) * 0.30f);

    float d0 = length(w - a0);
    float d1 = length(w - a1);
    float d2 = length(w - a2);
    float d3 = length(w - a3);

    float w0 = exp(-d0 * d0 * 1.55f) + 0.06f;
    float w1 = exp(-d1 * d1 * 1.48f) + 0.06f;
    float w2 = exp(-d2 * d2 * 1.65f) + 0.06f;
    float w3 = exp(-d3 * d3 * 1.52f) + 0.06f;
    float wSum = max(w0 + w1 + w2 + w3, 1e-4f);

    float3 col = (c0 * w0 + c1 * w1 + c2 * w2 + c3 * w3) / wSum;

    // Subtle silky fold highlight where fluid currents meet.
    float fold = sin(w.x * 3.1f + w.y * 2.4f - t * 0.5f) * 0.5f + 0.5f;
    float silkLift = smoothstep(0.56f, 1.0f, fold) * 0.08f;
    col += mix(c0, float3(1.0f), 0.35f) * silkLift;

    // Gentle vibrancy boost so muted album art still feels lush.
    float lum = dot(col, float3(0.2126f, 0.7152f, 0.0722f));
    col = max(mix(float3(lum), col, 1.14f), float3(0.0f));

    // Soft edge vignette keeping focus on artwork and active lyrics.
    float2 vigUv = (uv - 0.5f) * 2.0f;
    float vignette = 1.0f - dot(vigUv, vigUv) * 0.16f;
    col *= clamp(vignette, 0.74f, 1.0f);

    // Luminance-aware darkening so bright album covers never wash out white lyrics.
    float lumaAfter = dot(col, float3(0.2126f, 0.7152f, 0.0722f));
    float autoDim = smoothstep(0.32f, 0.85f, lumaAfter) * 0.34f;
    col *= (1.0f - clamp(dimAmount + autoDim, 0.0f, 0.70f));

    // Delicate ±0.5/255 dither to prevent gradient banding on large Retina displays.
    float dither = (hash21(position) - 0.5f) / 255.0f;
    col = clamp(col + dither, 0.0f, 1.0f);

    return half4(half3(col), half(1.0f));
}

// MARK: - Subtle Pearlescent Sheen for Active Lyric Line

[[ stitchable ]] half4 lyricActiveSheen(
    float2 position,
    half4 currentColor,
    float lineWidth,
    float time,
    half4 tintColor
) {
    float a = float(currentColor.a);
    if (a <= 0.002f) {
        return currentColor;
    }

    float3 rgb = float3(currentColor.rgb) / a;
    float safeW = max(lineWidth, 1.0f);
    float u = clamp(position.x / safeW, 0.0f, 1.0f);

    // Slow traveling luminous sheen strictly inside the active lyric glyph pixels.
    float sweepPos = fract(time * 0.16f) * 1.6f - 0.3f;
    float dist = (u - sweepPos) / 0.24f;
    float band = exp(-(dist * dist));

    float3 tint = toSafeRGB(tintColor);
    float3 sheenCol = mix(float3(1.0f), tint, 0.36f);
    float3 baseTint = mix(rgb, sheenCol, 0.14f);
    float3 outRGB = clamp(mix(baseTint, float3(1.0f), band * 0.55f), 0.0f, 1.0f);

    return half4(half3(outRGB * a), half(a));
}

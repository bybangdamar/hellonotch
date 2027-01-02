#include <metal_stdlib>
using namespace metal;

constant float kPi = 3.14159265359f;
constant float kSplashLifetime = 2.25f;

// MARK: - Math & SDF Helpers

inline float hash21(float2 p) {
    p = fract(p * float2(123.34f, 456.21f));
    p += dot(p, p + 45.32f);
    return fract(p.x * p.y);
}

inline float smoothNoise(float2 p) {
    float2 i = floor(p);
    float2 f = fract(p);
    float2 u = f * f * (3.0f - 2.0f * f);

    float a = hash21(i);
    float b = hash21(i + float2(1.0f, 0.0f));
    float c = hash21(i + float2(0.0f, 1.0f));
    float d = hash21(i + float2(1.0f, 1.0f));

    return mix(mix(a, b, u.x), mix(c, d, u.x), u.y);
}

inline float pseudoRand(float seed, float idx) {
    return fract(sin(seed * 12.9898f + idx * 78.233f) * 43758.5453f);
}

inline float smin(float a, float b, float k) {
    float safeK = max(k, 1e-4f);
    float h = clamp(0.5f + 0.5f * (b - a) / safeK, 0.0f, 1.0f);
    return mix(b, a, h) - safeK * h * (1.0f - h);
}

inline float sdEllipse(float2 p, float2 center, float2 radii) {
    float2 r = max(radii, float2(0.35f));
    float2 q = (p - center) / r;
    return (length(q) - 1.0f) * min(r.x, r.y);
}

inline float sdCapsule(float2 p, float2 a, float2 b, float r1, float r2) {
    float2 pa = p - a;
    float2 ba = b - a;
    float h = clamp(dot(pa, ba) / max(dot(ba, ba), 1e-4f), 0.0f, 1.0f);
    return length(pa - ba * h) - mix(r1, r2, h);
}

/// Smooth surface-tension teardrop with bulbous belly and delicate curved tail.
inline float sdTeardrop(float2 p, float2 belly, float2 tip, float rBelly, float rTip) {
    float2 pa = p - belly;
    float2 ba = tip - belly;
    float denom = max(dot(ba, ba), 1e-4f);
    float h = clamp(dot(pa, ba) / denom, 0.0f, 1.0f);
    float s = h * h * (3.0f - 2.0f * h);
    float pinch = 1.0f - 0.14f * sin(h * kPi);
    float r = mix(rBelly, rTip, s) * pinch;
    return length(pa - ba * h) - r;
}

inline float4 overPM(float4 src, float4 dst) {
    return src + dst * (1.0f - src.a);
}

/// Smooth continuous envelope for Reset whirlpool (steps >= 1.5) or compact curve for '-' taps.
inline float drainEnvelope(float q, float steps) {
    if (q <= 0.0f || q >= 1.0f) {
        return 0.0f;
    }

    if (steps >= 1.5f) {
        // Smooth vortex opening (0..0.18), sustained steady plateau, then gentle close (0.78..1.0).
        float openCurve = smoothstep(0.0f, 0.18f, q);
        float closeCurve = 1.0f - smoothstep(0.78f, 1.0f, q);
        return clamp(openCurve * closeCurve, 0.0f, 1.0f);
    }

    // Compact quick-suction envelope for single '-' glass removal.
    float openCurve = sin(min(q * 2.4f, 1.0f) * kPi * 0.5f);
    float tailFade = exp(-q * 1.75f) * (1.0f - smoothstep(0.68f, 1.0f, q));
    return clamp(openCurve * tailFade * 1.90f, 0.0f, 1.10f);
}


// MARK: - 3D Wave Surface Heightfield

inline float singleSplashRipple(float xNorm, float4 s, float zDepthFactor) {
    // s = (impactXNorm, dtSinceImpact, fallDuration, seed)
    if (s.z <= 0.0f || s.y < 0.0f || s.y >= kSplashLifetime) {
        return 0.0f;
    }
    float dt = s.y;
    float dx = abs(xNorm - s.x);

    float craterSigma = 0.056f + dt * 0.016f;
    float craterEnv = exp(-(dx * dx) / (2.0f * craterSigma * craterSigma));
    float crater = exp(-dt * 4.2f) * sin(dt * 14.5f) * 11.2f * craterEnv;

    float frontDist = dt * 0.62f;
    float ringSigma = 0.052f + dt * 0.025f;
    float distRing = dx - frontDist;
    float ringEnv = exp(-(distRing * distRing) / (2.0f * ringSigma * ringSigma));
    float ring = sin(distRing * 40.0f - dt * 13.0f) * ringEnv * exp(-dt * 2.15f) * 11.0f;

    float slosh = exp(-dt * 2.8f) * sin(dt * 9.6f) * 1.9f;

    return (crater + ring + slosh) * zDepthFactor;
}

inline float singleDrainOffset(float xNorm, float4 d, float steps, float zDepthFactor) {
    // d = (drainXNorm, elapsed, duration, strength)
    if (d.w <= 0.0f || d.z <= 0.0f || d.y < 0.0f || d.y >= d.z) {
        return 0.0f;
    }
    float elapsed = d.y;
    float q = elapsed / max(d.z, 0.01f);
    float env = drainEnvelope(q, steps);
    float strength = d.w;
    float dx = abs(xNorm - d.x);

    if (steps >= 1.5f) {
        // Wide stable central funnel without stepped surges.
        float sigma = 0.084f + 0.028f * sin(min(q, 1.0f) * kPi);
        float dip = exp(-(dx * dx) / (2.0f * sigma * sigma)) * 20.0f * env * strength;

        float ringEnv = exp(-(dx * dx) / (2.0f * 0.24f * 0.24f));
        float suctionWave = sin(dx * 36.0f + elapsed * 11.5f) * ringEnv * env * 2.2f * strength;

        float slosh = sin(elapsed * 4.6f) * exp(-q * 1.4f) * (1.0f - smoothstep(0.80f, 1.0f, q)) * 1.0f * strength;
        return (dip + suctionWave + slosh) * zDepthFactor;
    }

    // Small localized suction dimple for single '-' tap.
    float sigma = 0.058f + q * 0.032f;
    float dip = exp(-(dx * dx) / (2.0f * sigma * sigma)) * 14.5f * env * strength;

    float ringEnv = exp(-(dx * dx) / (2.0f * 0.15f * 0.15f));
    float suctionWave = sin(dx * 48.0f + elapsed * 14.5f) * ringEnv * env * 2.2f * strength;

    float slosh = exp(-elapsed * 3.2f) * sin(elapsed * 8.4f) * 1.6f * strength;
    return (dip + suctionWave + slosh) * zDepthFactor;
}


inline float waveOffsetY(
    float xNorm,
    float time,
    float zLayer, // 0 = front meniscus, 1 = back perspective edge
    float4 s0,
    float4 s1,
    float4 s2,
    float4 s3,
    float4 d0,
    float4 d1,
    float2 drainSteps
) {
    float w1 = sin(xNorm * 1.45f * 2.0f * kPi + time * 0.62f + zLayer * 1.55f);
    float w2 = sin(xNorm * 2.35f * 2.0f * kPi - time * 0.48f + 1.4f + zLayer * 2.10f);
    float w3 = sin(xNorm * 3.80f * 2.0f * kPi + time * 0.85f + 2.8f - zLayer * 1.25f);

    float baseAmp = mix(6.8f, 9.2f, zLayer);
    float swell = (w1 * 0.56f + w2 * 0.30f + w3 * 0.14f) * baseAmp;
    float crestVal = max(0.0f, w1 * 0.5f + 0.5f);
    swell -= pow(max(crestVal, 1e-4f), 2.5f) * 2.6f;

    float rScale = mix(1.0f, 0.52f, zLayer);
    float rip = singleSplashRipple(xNorm, s0, rScale)
              + singleSplashRipple(xNorm, s1, rScale)
              + singleSplashRipple(xNorm, s2, rScale)
              + singleSplashRipple(xNorm, s3, rScale);
    rip = tanh(rip / 19.0f) * 19.0f;

    float dScale = mix(1.0f, 0.68f, zLayer);
    float drainDip = singleDrainOffset(xNorm, d0, drainSteps.x, dScale)
                   + singleDrainOffset(xNorm, d1, drainSteps.y, dScale);
    drainDip = tanh(drainDip / 28.0f) * 28.0f;

    // Subtle upward capillary meniscus where water meets the left/right container walls.
    float wallMeniscus = -4.0f * (exp(-xNorm * 22.0f) + exp(-(1.0f - xNorm) * 22.0f)) * mix(1.0f, 0.45f, zLayer);

    return swell + rip + drainDip + wallMeniscus;
}

inline float2 getSurfaceY(
    float xNorm,
    float baseFrontY,
    float depthBand,
    float time,
    float4 s0,
    float4 s1,
    float4 s2,
    float4 s3,
    float4 d0,
    float4 d1,
    float2 drainSteps
) {
    float frontY = baseFrontY + waveOffsetY(xNorm, time, 0.0f, s0, s1, s2, s3, d0, d1, drainSteps);
    float backY  = (baseFrontY - depthBand) + waveOffsetY(xNorm, time, 1.0f, s0, s1, s2, s3, d0, d1, drainSteps);
    frontY = max(frontY, backY + 3.5f);
    return float2(backY, frontY);
}

// MARK: - Natural Waterdrop & Fluid-Mesh Crown Splash (SDF)

inline float sdSplashSlot(float2 p, float width, float surfaceY, float4 s) {
    if (s.z <= 0.0f) {
        return 1000.0f;
    }

    float impactX = s.x * width;
    float dt = s.y;
    float fallDur = s.z;
    float seed = s.w;

    // 1. Free-falling natural teardrop + subtle capillary wake bead
    if (dt < 0.0f && dt >= -fallDur - 0.05f) {
        float u = clamp((dt + fallDur) / max(fallDur, 0.001f), 0.0f, 1.0f);
        float yBottom = mix(-8.0f, surfaceY + 2.0f, u * u);
        if (abs(p.x - impactX) > 26.0f || p.y < yBottom - 44.0f || p.y > surfaceY + 8.0f) {
            return 1000.0f;
        }

        float rBelly = 4.65f + 0.30f * sin(u * 2.5f * kPi);
        float tailLen = 2.2f + u * 9.8f;
        float2 bellyCenter = float2(impactX, yBottom - rBelly);
        float2 tipCenter   = float2(impactX, yBottom - rBelly - tailLen);
        float d = sdTeardrop(p, bellyCenter, tipCenter, rBelly, 0.85f);

        if (u > 0.28f) {
            float wakeFade = smoothstep(0.28f, 0.48f, u);
            float wakeR = 1.65f * wakeFade * (1.0f - 0.14f * u);
            float2 wakeCenter = float2(impactX, tipCenter.y - (5.0f + u * 4.5f));
            d = min(d, length(p - wakeCenter) - wakeR);
        }

        float kiss = smoothstep(0.84f, 1.0f, u);
        if (kiss > 0.001f) {
            float dMeniscus = sdEllipse(p, float2(impactX, surfaceY + 1.5f), float2(4.0f + kiss * 6.5f, 0.5f + kiss * 3.0f));
            d = smin(d, dMeniscus, 5.0f * kiss);
        }

        return d;
    }

    // 2. Zero-origin blooming crown wall, Worthington jet, and velocity-aligned droplets
    if (dt < 0.0f || dt >= 1.25f) {
        return 1000.0f;
    }

    if (abs(p.x - impactX) > 165.0f || p.y < surfaceY - 155.0f || p.y > surfaceY + 18.0f) {
        return 1000.0f;
    }

    float q = dt / 1.25f;
    float rise = sin(min(q * 1.55f, 1.0f) * kPi * 0.5f);
    float settle = smoothstep(0.30f, 1.0f, q);
    float dCrown = 1000.0f;

    float collarW = 10.5f + rise * 42.0f * (1.0f - settle * 0.35f);
    float collarH = 3.5f + sin(min(q * 1.35f, 1.0f) * kPi) * 8.5f;
    if (collarH > 0.4f) {
        dCrown = sdEllipse(p, float2(impactX, surfaceY + 1.5f), float2(collarW, collarH));
    }

    float armU = clamp(dt / 0.88f, 0.0f, 1.0f);
    float armArch = sin(armU * kPi);
    float armBaseEnv = sin(pow(max(armU, 1e-4f), 0.55f) * kPi);
    float armMidEnv  = sin(pow(max(armU, 1e-4f), 0.65f) * kPi);
    float armTipEnv  = sin(pow(max(armU, 1e-4f), 0.72f) * kPi);

    float ribU = clamp(dt / 0.74f, 0.0f, 1.0f);
    float ribArch = sin(ribU * kPi);

    float dSatellites = 1000.0f;

    for (int side = -1; side <= 1; side += 2) {
        float dir = float(side);
        float asym = 0.88f + pseudoRand(seed, dir > 0.0f ? 2.0f : 5.0f) * 0.24f;

        if (armU > 0.001f && armU < 0.999f) {
            float midX = dir * (4.0f + armU * 32.0f * asym);
            float midY = -(armArch * 34.0f * asym);
            float arcX = dir * (6.0f + armU * 62.0f * asym);
            float arcY = -(armArch * 52.0f * asym);

            float rBase = 8.4f * armBaseEnv;
            float rMid  = 5.8f * armMidEnv;
            float rTip  = 3.4f * armTipEnv;

            if (rBase > 0.35f) {
                float dSeg1 = sdCapsule(
                    p,
                    float2(impactX + dir * 6.0f, surfaceY + 1.5f),
                    float2(impactX + midX, surfaceY + midY),
                    rBase,
                    max(0.4f, rMid)
                );
                float dSeg2 = sdCapsule(
                    p,
                    float2(impactX + midX, surfaceY + midY),
                    float2(impactX + arcX, surfaceY + arcY),
                    max(0.4f, rMid),
                    max(0.35f, rTip)
                );
                float arm = smin(dSeg1, dSeg2, 7.5f);
                dCrown = smin(dCrown, arm, 9.0f);
            }
        }

        if (ribU > 0.001f && ribU < 0.999f) {
            float ribX = dir * (4.0f + ribU * 22.0f * asym);
            float ribY = -(ribArch * 38.0f * asym);
            float rRib = 5.4f * ribArch;
            if (rRib > 0.35f) {
                float dRib = sdCapsule(
                    p,
                    float2(impactX + dir * 3.0f, surfaceY + 1.0f),
                    float2(impactX + ribX, surfaceY + ribY),
                    rRib * 1.15f,
                    max(0.35f, rRib * 0.65f)
                );
                dCrown = smin(dCrown, dRib, 7.5f);
            }
        }

        for (int j = 0; j < 4; j++) {
            float fj = float(j);
            float jSeed = fj * 7.1f + (dir > 0.0f ? 11.0f : 23.0f);
            float delay = fj * 0.022f;
            float ldt = dt - delay;
            if (ldt <= 0.0f || ldt > 0.96f) {
                continue;
            }

            float vx = dir * (28.0f + fj * 23.0f + (pseudoRand(seed, jSeed) - 0.5f) * 18.0f);
            float vy0 = -(116.0f + (3.0f - abs(fj - 1.5f)) * 22.0f + (pseudoRand(seed, jSeed + 3.0f) - 0.5f) * 24.0f);
            float grav = 385.0f;

            float bx = impactX + vx * ldt;
            float by = surfaceY - 1.0f + vy0 * ldt + 0.5f * grav * ldt * ldt;
            if (by > surfaceY + 10.0f) {
                continue;
            }

            float lifeFade = 1.0f - smoothstep(0.68f, 0.96f, ldt);
            float br = (2.15f + (1.0f - fj * 0.16f) * 1.95f) * lifeFade;
            if (br < 0.3f) {
                continue;
            }

            float2 vel = float2(vx, vy0 + grav * ldt);
            float speed = length(vel);
            float2 vDir = vel / max(speed, 1.0f);
            float tail = min(br * 2.0f, br * (speed / 128.0f));
            float2 dBelly = float2(bx, by) + vDir * (tail * 0.25f);
            float2 dTip   = dBelly - vDir * max(tail, 0.05f);
            float dDrop = (tail > 0.35f)
                ? sdTeardrop(p, dBelly, dTip, br, max(0.45f, br * 0.38f))
                : (length(p - float2(bx, by)) - br);

            if (ldt < 0.11f) {
                float k = 4.2f * (1.0f - ldt / 0.11f);
                dCrown = smin(dCrown, dDrop, k);
            } else {
                dSatellites = min(dSatellites, dDrop);
            }
        }
    }

    float jetU = (dt - 0.13f) / 0.78f;
    if (jetU > 0.0f && jetU < 1.0f) {
        float jetArch = sin(jetU * kPi);
        float jetHeight = jetArch * 52.0f;
        float jetW = 6.2f * jetArch;
        if (jetW > 0.35f) {
            float dJet = sdCapsule(
                p,
                float2(impactX, surfaceY + 2.0f),
                float2(impactX, surfaceY - jetHeight),
                jetW * 1.32f,
                max(0.55f, jetW * 0.70f)
            );
            dCrown = smin(dCrown, dJet, 7.2f);
        }

        float beadU = clamp((dt - 0.18f) / 0.76f, 0.0f, 1.0f);
        if (beadU > 0.01f && beadU < 0.99f) {
            float beadArch = sin(beadU * kPi);
            float beadR = 3.9f * beadArch;
            float beadY = surfaceY - (jetHeight + beadArch * 18.0f);
            float dBead = sdEllipse(p, float2(impactX, beadY), float2(beadR, beadR * (1.0f + 0.16f * (1.0f - beadArch))));
            if (beadU < 0.28f) {
                float pinchK = mix(5.5f, 0.9f, smoothstep(0.10f, 0.28f, beadU));
                dCrown = smin(dCrown, dBead, pinchK);
            } else {
                dSatellites = min(dSatellites, dBead);
            }
        }
    }

    return min(dCrown, dSatellites);
}

inline float evalAllSplashes(
    float2 p,
    float width,
    float sy0,
    float sy1,
    float sy2,
    float sy3,
    float4 s0,
    float4 s1,
    float4 s2,
    float4 s3
) {
    float d = sdSplashSlot(p, width, sy0, s0);
    d = min(d, sdSplashSlot(p, width, sy1, s1));
    d = min(d, sdSplashSlot(p, width, sy2, s2));
    d = min(d, sdSplashSlot(p, width, sy3, s3));
    return d;
}

// MARK: - Caustics & Bubbles

inline float causticPattern(float2 p, float time) {
    float2 q = p * float2(0.022f, 0.036f);
    float n1 = smoothNoise(q + float2(time * 0.28f, -time * 0.14f));
    float n2 = smoothNoise(q * 1.75f + float2(-time * 0.22f, time * 0.18f) + n1 * 1.35f);
    float ridge = 1.0f - abs(n2 * 2.0f - 1.0f);
    float c1 = pow(max(clamp(ridge, 0.0f, 1.0f), 1e-4f), 4.0f);

    float n3 = smoothNoise(q * 1.35f + float2(3.7f - time * 0.19f, time * 0.11f));
    float ridge2 = 1.0f - abs(n3 * 2.0f - 1.0f);
    float c2 = pow(max(clamp(ridge2, 0.0f, 1.0f), 1e-4f), 5.0f);
    return clamp(c1 * 0.72f + c2 * 0.48f, 0.0f, 1.0f);
}

inline float4 shadeSingleBubble(float2 p, float2 center, float radius, float alphaScale) {
    float2 dVec = p - center;
    float dist = length(dVec);
    if (dist > radius + 1.0f) {
        return float4(0.0f);
    }
    float edgeAA = 1.0f - smoothstep(radius - 0.6f, radius + 0.6f, dist);
    float rn = clamp(dist / max(radius, 0.5f), 0.0f, 1.0f);
    float nz = sqrt(max(0.0f, 1.0f - rn * rn));
    float3 N = float3(dVec / max(radius, 0.5f), nz);

    float fresnel = pow(max(1.0f - clamp(nz, 0.0f, 1.0f), 1e-4f), 2.3f);
    float3 L = normalize(float3(-0.45f, -0.70f, 0.55f));
    float spec = pow(max(dot(N, L), 0.0f), 24.0f);

    float3 col = mix(float3(0.85f, 0.98f, 1.0f), float3(1.0f), spec);
    float a = (0.09f + fresnel * 0.58f + spec * 0.78f) * edgeAA * alphaScale;
    a = clamp(a, 0.0f, 0.90f);
    return float4(col * a, a);
}

constant float kAmbientBubbleSpeed[9]    = { 0.056f, 0.072f, 0.051f, 0.080f, 0.063f, 0.075f, 0.054f, 0.069f, 0.061f };
constant float kAmbientBubblePhase[9]    = { 0.12f, 0.47f, 0.81f, 0.29f, 0.64f, 0.05f, 0.53f, 0.91f, 0.38f };
constant float kAmbientBubbleSwayFreq[9] = { 0.88f, 1.12f, 0.76f, 1.24f, 0.95f, 1.08f, 0.82f, 1.19f, 0.91f };
constant float kAmbientBubbleRadius[9]   = { 2.4f, 3.6f, 2.1f, 3.2f, 4.0f, 2.3f, 3.4f, 2.7f, 3.8f };

// MARK: - Main Stitchable Fragment Shader

[[ stitchable ]] half4 hydrationLiquid(
    float2 position,
    half4 currentColor,
    float2 size,
    float time,
    float progress,
    half4 baseColor,
    float isDarkSurface,
    float4 splash0,
    float4 splash1,
    float4 splash2,
    float4 splash3,
    float4 drain0,
    float4 drain1,
    float2 drainSteps
) {
    (void)currentColor;
    float width = max(size.x, 1.0f);
    float height = max(size.y, 1.0f);
    float xNorm = clamp(position.x / width, 0.0f, 1.0f);
    float clampedProgress = clamp(progress, 0.0f, 1.0f);

    float waterLevel = clamp(0.14f + clampedProgress * 0.72f, 0.14f, 0.86f);
    float baseFrontY = height * (1.0f - waterLevel);
    float depthBand = mix(11.0f, 22.0f, clampedProgress);

    bool hasActiveSplash = (splash0.z > 0.0f) || (splash1.z > 0.0f) || (splash2.z > 0.0f) || (splash3.z > 0.0f);
    bool hasActiveDrain = (drain0.w > 0.0f && drain0.z > 0.0f) || (drain1.w > 0.0f && drain1.z > 0.0f);

    // Fast early-exit for empty air pixels well above the wave crest (saves ~50-60% fragment math when idle).
    if (!hasActiveSplash && !hasActiveDrain && position.y < (baseFrontY - depthBand - 22.0f)) {
        return half4(0.0h);
    }

    float3 bCol = clamp(float3(baseColor.rgb) / max(float(baseColor.a), 0.001f), 0.0f, 1.0f);
    float3 deepCol = bCol * float3(0.16f, 0.22f, 0.28f);
    float3 midCol  = bCol * 0.68f + float3(0.02f, 0.06f, 0.07f);
    float3 shallowCol = mix(bCol, float3(0.76f, 0.98f, 0.97f), 0.42f);
    float3 sssGlowCol = mix(bCol, float3(0.84f, 1.0f, 0.99f), 0.56f);
    float3 rimWhite = float3(0.95f, 0.99f, 1.0f);
    float3 fresnelSkyCol = isDarkSurface > 0.5f
        ? mix(shallowCol, float3(0.82f, 0.92f, 1.0f), 0.58f)
        : mix(rimWhite, shallowCol, 0.20f);

    float dxEps = 0.0045f;
    float2 yC = getSurfaceY(xNorm, baseFrontY, depthBand, time, splash0, splash1, splash2, splash3, drain0, drain1, drainSteps);
    float2 yL = getSurfaceY(max(0.0f, xNorm - dxEps), baseFrontY, depthBand, time, splash0, splash1, splash2, splash3, drain0, drain1, drainSteps);
    float2 yR = getSurfaceY(min(1.0f, xNorm + dxEps), baseFrontY, depthBand, time, splash0, splash1, splash2, splash3, drain0, drain1, drainSteps);

    float backY  = yC.x;
    float frontY = yC.y;
    float backSlope  = (yR.x - yL.x) / (2.0f * dxEps * width);
    float frontSlope = (yR.y - yL.y) / (2.0f * dxEps * width);

    float3 keyL = normalize(float3(-0.36f, -0.78f, 0.50f));
    float3 fillL = normalize(float3(0.58f, -0.62f, 0.52f));
    float3 viewV = float3(0.0f, 0.0f, 1.0f);
    float3 halfKey = normalize(keyL + viewV);
    float3 halfFill = normalize(fillL + viewV);

    float4 outPM = float4(0.0f);
    float4 drainSlots[2] = { drain0, drain1 };
    float dStepsArr[2] = { drainSteps.x, drainSteps.y };

    float farY = backY - 5.0f + sin(xNorm * 2.2f * kPi - time * 0.35f + 0.8f) * 3.5f;
    if (position.y >= farY - 1.2f && position.y < backY + 4.0f) {
        float farCov = smoothstep(farY - 1.2f, farY + 1.2f, position.y);
        float3 farCol = mix(shallowCol, midCol, 0.45f);
        float farAlpha = 0.28f * farCov;
        outPM = overPM(float4(farCol * farAlpha, farAlpha), outPM);
    }

    // 1. 3D PERSPECTIVE TOP WATER SURFACE
    if (position.y >= backY - 1.5f && position.y <= frontY + 1.5f) {
        float topEdgeAA = smoothstep(backY - 1.5f, backY + 1.2f, position.y);
        float v = clamp((position.y - backY) / max(frontY - backY, 1.0f), 0.0f, 1.0f);

        float slopeX = mix(backSlope, frontSlope, v);
        float rippleNoise = (smoothNoise(float2(position.x * 0.045f + time * 0.55f, v * 4.5f - time * 0.40f)) - 0.5f) * 0.45f;
        float slopeZ = -0.34f + (v - 0.5f) * 0.28f + rippleNoise;
        float3 N = normalize(float3(-slopeX * 1.15f, slopeZ, 1.0f));

        float fresnel = pow(max(1.0f - clamp(dot(N, viewV), 0.0f, 1.0f), 1e-4f), 2.4f);
        float spec1 = pow(max(dot(N, halfKey), 0.0f), 28.0f);
        float spec2 = pow(max(dot(N, halfFill), 0.0f), 14.0f);
        float caust = causticPattern(float2(position.x, position.y * 1.55f), time * 1.25f);

        float3 surfCol = mix(shallowCol, midCol, 0.22f + v * 0.28f);
        surfCol += sssGlowCol * (0.18f * (1.0f - v) + caust * 0.16f);
        surfCol = mix(surfCol, fresnelSkyCol, fresnel * 0.58f);
        surfCol += rimWhite * (spec1 * 0.62f + spec2 * 0.22f);

        float backD = max(0.0f, (position.y - backY) / 2.2f);
        float backRim = exp(-(backD * backD));
        surfCol = mix(surfCol, rimWhite, backRim * 0.46f);

        float midSurfY = (backY + frontY) * 0.5f;

        // Outward elliptical splash rings (+1)
        float4 slots[4] = { splash0, splash1, splash2, splash3 };
        for (int i = 0; i < 4; i++) {
            float4 s = slots[i];
            if (s.z <= 0.0f) continue;
            float ix = s.x * width;
            if (s.y >= 0.0f && s.y < 0.72f) {
                for (int r = 0; r < 2; r++) {
                    float rdt = s.y - float(r) * 0.11f;
                    if (rdt <= 0.0f || rdt > 0.58f) continue;
                    float rp = rdt / 0.58f;
                    float rx = 10.0f + rp * (r == 0 ? 74.0f : 52.0f);
                    float ry = 2.8f + rp * (r == 0 ? 9.5f : 6.8f);
                    float er = length(float2((position.x - ix) / rx, (position.y - midSurfY) / ry));
                    float ringDist = (er - 1.0f) / 0.09f;
                    float ringLine = exp(-(ringDist * ringDist));
                    float ringAlpha = (1.0f - rp) * (1.0f - rp) * (r == 0 ? 0.62f : 0.40f);
                    surfCol = mix(surfCol, rimWhite, ringLine * ringAlpha);
                }
            } else if (s.y < 0.0f && s.y >= -s.z) {
                float u = clamp((s.y + s.z) / max(s.z, 0.001f), 0.0f, 1.0f);
                float rr = mix(11.0f, 5.5f, u);
                float er = length(float2((position.x - ix) / rr, (position.y - midSurfY) / (rr * 0.28f)));
                surfCol = mix(surfCol, rimWhite, exp(-er * er * 1.4f) * u * 0.34f);
            }
        }

        // Inward-contracting whirlpool rings ('-' compact or Reset wide sustained)
        for (int i = 0; i < 2; i++) {
            float4 dr = drainSlots[i];
            float st = dStepsArr[i];
            if (dr.w <= 0.0f || dr.z <= 0.0f || dr.y < 0.0f || dr.y >= dr.z) continue;
            float q = dr.y / max(dr.z, 0.01f);
            float env = drainEnvelope(q, st);
            float ix = dr.x * width;
            bool isStaged = st >= 1.5f;
            float strengthScale = min(dr.w, isStaged ? 1.65f : 1.15f);

            float erMouth = length(float2((position.x - ix) / (17.0f * strengthScale), (position.y - midSurfY) / (isStaged ? 6.2f : 4.8f)));
            surfCol = mix(surfCol, deepCol, exp(-(erMouth * erMouth) * 1.35f) * env * (isStaged ? 0.48f : 0.38f));

            float ringPeriod = isStaged ? 0.48f : 0.50f;
            int ringCount = isStaged ? 3 : 2;
            for (int r = 0; r < ringCount; r++) {
                float rp = fract(dr.y / ringPeriod + float(r) / float(ringCount));
                float rx = mix((isStaged ? 70.0f : 56.0f) * strengthScale, 4.5f, rp);
                float ry = mix(isStaged ? 10.5f : 8.0f, 1.4f, rp);
                float er = length(float2((position.x - ix) / rx, (position.y - midSurfY) / ry));
                float ringDist = (er - 1.0f) / 0.10f;
                float ringLine = exp(-(ringDist * ringDist));
                float ringAlpha = sin(rp * kPi) * env * (isStaged ? 0.56f : 0.48f) * (1.0f - float(r) * 0.14f);
                surfCol = mix(surfCol, rimWhite, ringLine * ringAlpha);
            }
        }

        float surfAlpha = clamp(mix(0.58f, 0.80f, v) + fresnel * 0.20f + spec1 * 0.22f, 0.0f, 0.94f) * topEdgeAA;
        outPM = overPM(float4(surfCol * surfAlpha, surfAlpha), outPM);
    }

    // 2. FRONT VOLUMETRIC WATER BODY
    if (position.y >= frontY - 1.5f) {
        float frontCov = smoothstep(frontY - 1.5f, frontY + 1.0f, position.y);
        float dPx = max(0.0f, position.y - frontY);
        float depthNorm = clamp(dPx / max(height - frontY, 1.0f), 0.0f, 1.0f);

        float3 beerLambert = exp(-dPx * float3(0.024f, 0.014f, 0.009f));
        float3 depthCurve = mix(float3(pow(max(depthNorm, 1e-4f), 0.78f)), 1.0f - beerLambert, 0.62f);
        float3 bodyCol = mix(midCol, deepCol, clamp(depthCurve, 0.0f, 1.0f));

        float subGlow = exp(-dPx / 16.0f);
        bodyCol = mix(bodyCol, sssGlowCol, subGlow * 0.56f);

        float caustMask = exp(-dPx / 58.0f) * smoothstep(2.0f, 14.0f, dPx);
        if (caustMask > 0.015f) {
            float caust = causticPattern(position + float2(0.0f, sin(xNorm * 6.0f + time * 0.7f) * 8.0f), time);
            bodyCol += sssGlowCol * caust * caustMask * 0.26f;
        }

        // Swirling vortex suction column inside the water body
        for (int i = 0; i < 2; i++) {
            float4 dr = drainSlots[i];
            float st = dStepsArr[i];
            if (dr.w <= 0.0f || dr.z <= 0.0f || dr.y < 0.0f || dr.y >= dr.z) continue;
            float q = dr.y / max(dr.z, 0.01f);
            float env = drainEnvelope(q, st);
            bool isStaged = st >= 1.5f;
            float strengthScale = min(dr.w, isStaged ? 1.6f : 1.15f);
            float dxPx = position.x - dr.x * width;
            float maxDepth = isStaged ? 145.0f : 105.0f;
            float funnelHalfW = ((isStaged ? 6.0f : 4.2f) + (isStaged ? 28.0f : 19.0f) * exp(-dPx / (isStaged ? 30.0f : 22.0f)))
                              * (0.62f + 0.38f * env)
                              * strengthScale;

            if (abs(dxPx) < funnelHalfW * 2.4f && dPx < maxDepth) {
                float depthFade = exp(-dPx / (isStaged ? 95.0f : 65.0f));
                float coreMask = exp(-(dxPx * dxPx) / max(funnelHalfW * funnelHalfW * 0.42f, 4.0f)) * depthFade;
                bodyCol = mix(bodyCol, deepCol, coreMask * env * (isStaged ? 0.50f : 0.40f));

                float spiralPhase = (dxPx / max(funnelHalfW, 1.0f)) * 1.45f + dPx * 0.085f - dr.y * (isStaged ? 9.5f : 11.0f);
                float ribbon = pow(max(0.0f, sin(spiralPhase * kPi)), 3.0f);
                float wallDist = abs(abs(dxPx) - funnelHalfW * 0.76f) / max(funnelHalfW * 0.40f, 1.8f);
                float wallGlow = exp(-(wallDist * wallDist)) * depthFade;
                bodyCol += sssGlowCol * (wallGlow * (isStaged ? 0.38f : 0.28f) + ribbon * coreMask * (isStaged ? 0.34f : 0.26f)) * env;
            }
        }

        float lipNorm = abs(position.y - frontY) / 2.2f;
        float lipBand = exp(-(lipNorm * lipNorm));
        float3 Nlip = normalize(float3(-frontSlope * 1.4f, -0.55f, 0.82f));
        float lipSpec = 0.42f + 0.58f * pow(max(dot(Nlip, halfKey), 0.0f), 6.0f);
        bodyCol = mix(bodyCol, rimWhite, lipBand * lipSpec * 0.78f);

        float baseAlpha = isDarkSurface > 0.5f
            ? mix(0.76f, 0.94f, pow(max(depthNorm, 1e-4f), 0.6f))
            : mix(0.72f, 0.92f, pow(max(depthNorm, 1e-4f), 0.6f));
        float bodyAlpha = clamp(baseAlpha + lipBand * 0.16f, 0.0f, 0.97f) * frontCov;

        outPM = overPM(float4(bodyCol * bodyAlpha, bodyAlpha), outPM);

        // Ambient rising water bubbles (pre-tabulated constants; zero sin-hash per pixel)
        float travel = max(24.0f, height - frontY + 8.0f);
        for (int b = 0; b < 9; b++) {
            float fb = float(b);
            float bxBase = fract(0.09f + fb * 0.107f);
            float progY = fract(time * kAmbientBubbleSpeed[b] + kAmbientBubblePhase[b]);
            float by = (height + 5.0f) - progY * travel;
            float br = kAmbientBubbleRadius[b];
            if (abs(position.y - by) > br + 1.0f) continue;

            float sway = sin(time * kAmbientBubbleSwayFreq[b] + fb * 2.1f) * 5.0f;
            float bx = bxBase * width + sway;
            float edgeFade = min(min(progY * 5.0f, (1.0f - progY) * 4.0f), 1.0f);
            float4 bColPM = shadeSingleBubble(position, float2(bx, by), br, 0.62f * edgeFade * frontCov);
            if (bColPM.a > 0.002f) {
                outPM = overPM(bColPM, outPM);
            }
        }

        // Submerged plunge bubbles right under splash impact zones (+1)
        float4 slots[4] = { splash0, splash1, splash2, splash3 };
        for (int i = 0; i < 4; i++) {
            float4 s = slots[i];
            if (s.z <= 0.0f || s.y <= 0.0f || s.y >= 1.35f) continue;
            float ix = s.x * width;
            float pNorm = s.y / 1.35f;
            for (int k = 0; k < 5; k++) {
                float fk = float(k);
                float j = pseudoRand(s.w, fk + 15.0f);
                float spread = (fk - 2.0f) * 9.5f * (0.65f + pNorm * 1.1f);
                float plunge = sin(min(pNorm, 1.0f) * kPi) * (20.0f + j * 22.0f) * exp(-pNorm * 0.5f);
                float sway = sin(s.y * 5.5f + fk * 1.7f) * 2.6f;
                float br = 1.8f + j * 2.1f;
                float fade = (1.0f - pNorm) * min(1.0f, s.y * 9.0f);
                float4 sbPM = shadeSingleBubble(position, float2(ix + spread + sway, frontY + 5.0f + plunge), br, 0.85f * fade * frontCov);
                if (sbPM.a > 0.002f) {
                    outPM = overPM(sbPM, outPM);
                }
            }
        }

        // Downward-spiraling entrained suction bubbles during '-' or staged Reset
        for (int i = 0; i < 2; i++) {
            float4 dr = drainSlots[i];
            float st = dStepsArr[i];
            if (dr.w <= 0.0f || dr.z <= 0.0f || dr.y < 0.0f || dr.y >= dr.z) continue;
            float q = dr.y / max(dr.z, 0.01f);
            float env = drainEnvelope(q, st);
            bool isStaged = st >= 1.5f;
            float ix = dr.x * width;
            float strengthScale = min(dr.w, isStaged ? 1.5f : 1.05f);
            int bubbleCount = isStaged ? 7 : 4;

            for (int k = 0; k < bubbleCount; k++) {
                float fk = float(k);
                float bProg = fract(dr.y * (isStaged ? 0.95f : 1.25f) + fk / float(bubbleCount));
                float by = frontY + 4.0f + bProg * (isStaged ? 96.0f : 68.0f);
                float helixR = ((isStaged ? 22.0f : 14.0f) * exp(-bProg * 1.6f) + 2.5f) * strengthScale;
                float angle = bProg * 11.5f + fk * 2.09f + dr.y * (isStaged ? 3.8f : 4.5f);
                float bx = ix + cos(angle) * helixR;
                float br = 1.6f + pseudoRand(fk, 3.3f) * (isStaged ? 2.0f : 1.5f);
                float bAlpha = sin(bProg * kPi) * env * 0.82f * frontCov;
                if (bAlpha > 0.01f) {
                    float4 dbPM = shadeSingleBubble(position, float2(bx, by), br, bAlpha);
                    if (dbPM.a > 0.002f) {
                        outPM = overPM(dbPM, outPM);
                    }
                }
            }
        }
    }

    // 3. WATERDROP & FLUID-MESH CROWN SPLASH
    float waterlineMask = 1.0f - smoothstep(frontY - 0.5f, frontY + 4.0f, position.y);

    if (hasActiveSplash && waterlineMask > 0.005f) {
        float sy0 = (splash0.z > 0.0f) ? getSurfaceY(splash0.x, baseFrontY, depthBand, time, splash0, splash1, splash2, splash3, drain0, drain1, drainSteps).y : baseFrontY;
        float sy1 = (splash1.z > 0.0f) ? getSurfaceY(splash1.x, baseFrontY, depthBand, time, splash0, splash1, splash2, splash3, drain0, drain1, drainSteps).y : baseFrontY;
        float sy2 = (splash2.z > 0.0f) ? getSurfaceY(splash2.x, baseFrontY, depthBand, time, splash0, splash1, splash2, splash3, drain0, drain1, drainSteps).y : baseFrontY;
        float sy3 = (splash3.z > 0.0f) ? getSurfaceY(splash3.x, baseFrontY, depthBand, time, splash0, splash1, splash2, splash3, drain0, drain1, drainSteps).y : baseFrontY;

        float dSplash = evalAllSplashes(position, width, sy0, sy1, sy2, sy3, splash0, splash1, splash2, splash3);
        if (dSplash < 1.8f) {
            // 3-tap forward difference (reuses dSplash; ~40% fewer SDF evaluations per splash pixel).
            float eps = 0.72f;
            float dR = evalAllSplashes(position + float2(eps, 0.0f), width, sy0, sy1, sy2, sy3, splash0, splash1, splash2, splash3);
            float dD = evalAllSplashes(position + float2(0.0f, eps), width, sy0, sy1, sy2, sy3, splash0, splash1, splash2, splash3);

            float2 grad = float2(dR - dSplash, dD - dSplash) / eps;
            float gradLen = max(length(grad), 0.72f);
            float signedPx = dSplash / gradLen;

            float gUnitLenSq = dot(grad / gradLen, grad / gradLen);
            float edgeProx = clamp(exp(min(0.0f, dSplash * 0.42f)), 0.0f, 1.0f);
            float nz = sqrt(max(0.05f, 1.0f - clamp(gUnitLenSq * edgeProx * 0.88f, 0.0f, 0.95f)));
            float3 N = normalize(float3((grad.x / gradLen) * edgeProx, (grad.y / gradLen) * edgeProx, nz));

            float edgeAA = 1.0f - smoothstep(-0.75f, 0.85f, signedPx);
            float coreDepth = smoothstep(0.0f, -8.5f, dSplash);
            float fresnel = pow(max(1.0f - clamp(N.z, 0.0f, 1.0f), 1e-4f), 1.85f);
            float specSharp = pow(max(dot(N, halfKey), 0.0f), 58.0f);
            float specBroad = pow(max(dot(N, halfFill), 0.0f), 18.0f);

            float3 exitL = normalize(float3(0.45f, 0.65f, 0.60f));
            float causticLens = pow(max(dot(N, exitL), 0.0f), 3.2f) * (1.0f - coreDepth * 0.45f);

            float3 sCore = isDarkSurface > 0.5f
                ? mix(shallowCol, midCol, coreDepth * 0.55f)
                : mix(midCol, deepCol, coreDepth * 0.35f);

            float3 sCol = mix(sCore, sssGlowCol, causticLens * 0.58f);
            sCol = mix(sCol, rimWhite, fresnel * 0.68f);
            sCol += rimWhite * (specSharp * 0.95f + specBroad * 0.28f);

            float baseBodyAlpha = isDarkSurface > 0.5f
                ? mix(0.56f, 0.80f, coreDepth)
                : mix(0.64f, 0.84f, coreDepth);
            float sAlpha = clamp(baseBodyAlpha + fresnel * 0.28f + specSharp * 0.35f, 0.0f, 0.98f)
                         * edgeAA
                         * waterlineMask;

            outPM = overPM(float4(sCol * sAlpha, sAlpha), outPM);
        }
    }

    float finalA = clamp(outPM.a, 0.0f, 1.0f);
    float3 finalPM = clamp(outPM.rgb, 0.0f, finalA);
    return half4(half3(finalPM), half(finalA));
}

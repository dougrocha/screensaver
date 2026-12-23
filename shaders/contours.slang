#include "screensaver.slang"

static const float LEVELS = 8.0;
static const float STRONG_EVERY = 3.0;

uint hash(int3 cell) {
    uint h = uint(cell.x) * 0x8da6b343u ^ uint(cell.y) * 0xd8163841u ^ uint(cell.z) * 0xcb1ab31fu;
    h = (h ^ (h >> 16)) * 0x7feb352du;
    h = (h ^ (h >> 15)) * 0x846ca68bu;
    return h ^ (h >> 16);
}

float slope(int3 cell, float3 from_corner) {
    let h = hash(cell);
    let gradient = float3(float(h & 1023u), float((h >> 10) & 1023u), float((h >> 20) & 1023u)) / 511.5 - 1.0;
    return dot(gradient, from_corner);
}

float noise(float3 p) {
    let cell = int3(floor(p));
    let f = frac(p);
    let u = f * f * f * (f * (f * 6.0 - 15.0) + 10.0);
    float corners[8];
    for (int i = 0; i < 8; i++) {
        let corner = int3(i & 1, (i >> 1) & 1, (i >> 2) & 1);
        corners[i] = slope(cell + corner, f - float3(corner));
    }
    return lerp(
        lerp(lerp(corners[0], corners[1], u.x), lerp(corners[2], corners[3], u.x), u.y),
        lerp(lerp(corners[4], corners[5], u.x), lerp(corners[6], corners[7], u.x), u.y),
        u.z);
}

float height(float2 p, float t) {
    let turned = float2(0.8 * p.x - 0.6 * p.y, 0.6 * p.x + 0.8 * p.y);
    return noise(float3(p, t)) + noise(float3(turned * 2.1 + 7.3, t * 1.3)) * 0.3;
}

[shader("fragment")]
float4 fragment_main(float4 position : SV_Position) : SV_Target {
    let px = position.xy;
    let p = (px - 0.5 * pc.resolution) / pc.resolution.y * 2.4;

    let level = height(p + float2(pc.time * 0.004, 0.0), pc.time * 0.018) * LEVELS;
    let nearest = round(level);
    let distance = abs(level - nearest) / max(fwidth(level), 1e-5);
    let strong = fmod(nearest, STRONG_EVERY) == 0.0;
    let width = strong ? pc.line_width * 1.6 : pc.line_width;
    let line = saturate(0.5 * width + 0.5 - distance);

    let lamp = smoothstep(-0.25, 0.45, noise(float3(p * 0.9 + 31.0, pc.time * 0.03)));
    let glow = exp(-distance / (pc.line_width * 6.0));
    var light = (line * (strong ? 1.0 : 0.6) + glow * 0.12) * (0.04 + 0.5 * lamp);

    let from_clock = length((px - pc.clock) / pc.clock_radii);
    light *= lerp(0.12, 1.0, smoothstep(0.7, 1.5, from_clock));

    let dither = float(hash(int3(int2(px), 0)) & 255u) / 255.0 - 0.5;
    let color = max(pc.color.rgb * light + (light > 0.002 ? dither / 255.0 : 0.0), 0.0);
    return added_light(color);
}

// Aurora: curtains of light that sway slowly over a few faint stars.

#include "screensaver.slang"

// Try changing these.
static const int CURTAINS = 3;
static const float SPEED = 0.06;
static const float BRIGHTNESS = 0.55;

// 0..1 for a whole-number position. Integer maths, so that neighbouring cells agree exactly.
float random(float2 p) {
    let cell = int2(p);
    uint h = uint(cell.x) * 0x8da6b343u ^ uint(cell.y) * 0xd8163841u;
    h = (h ^ (h >> 16)) * 0x7feb352du;
    h = (h ^ (h >> 15)) * 0x846ca68bu;
    return float((h ^ (h >> 16)) & 0xffffu) / 65535.0;
}

// Smooth noise in 0..1.
float noise(float2 p) {
    let cell = floor(p);
    let f = frac(p);
    let u = f * f * (3.0 - 2.0 * f);
    return lerp(
        lerp(random(cell), random(cell + float2(1, 0)), u.x),
        lerp(random(cell + float2(0, 1)), random(cell + float2(1, 1)), u.x),
        u.y);
}

// How bright one curtain is at p. x runs across the screen, y runs up from the bottom, 0..1.
float curtain(float2 p, float index, float t) {
    // The lower edge waves from side to side.
    let edge = 0.30 + 0.13 * index
        + 0.22 * (noise(float2(p.x * 1.3 + index * 9.0, t + index * 4.0)) - 0.5)
        + 0.05 * sin(p.x * 5.0 + t * 3.0 + index * 2.0);
    let above = p.y - edge;
    // Sharp at the bottom, fading slowly upwards.
    let body = smoothstep(-0.02, 0.03, above) * exp(-max(above, 0.0) * 5.0);
    // Vertical rays, and wide parts that come and go.
    let rays = 0.55 + 0.45 * noise(float2(p.x * 22.0 + index * 31.0, t * 4.0));
    let patches = smoothstep(0.25, 0.8, noise(float2(p.x * 0.9 - t * 0.7, index * 5.0 + t * 0.8)));
    return body * rays * patches;
}

float stars(float2 px) {
    let cell = floor(px / 90.0);
    let place = (cell + 0.15 + 0.7 * float2(random(cell), random(cell + 17.0))) * 90.0;
    let shown = step(0.6, random(cell + 41.0));
    let twinkle = 0.6 + 0.4 * sin(pc.time * 0.7 + random(cell + 5.0) * 6.283);
    return shown * twinkle * saturate(pc.line_width * 1.2 - length(px - place)) * 0.35;
}

[shader("fragment")]
float4 fragment_main(float4 position : SV_Position) : SV_Target {
    let px = position.xy;
    let p = float2(px.x / pc.resolution.y, 1.0 - px.y / pc.resolution.y);
    let t = pc.time * SPEED;

    // The accent colour, shifting towards a cooler one in the curtains further up.
    let cool = float3(0.25, 0.75, 0.65);
    var light = float3(0.0);
    for (int i = 0; i < CURTAINS; i++) {
        let tint = lerp(pc.color.rgb, cool, float(i) / float(max(CURTAINS - 1, 1)));
        light += tint * curtain(p, float(i), t);
    }
    light = light * BRIGHTNESS + stars(px);

    // Darker around the clock, so that it stays readable.
    light *= lerp(0.15, 1.0, smoothstep(0.7, 1.8, length((px - pc.clock) / pc.quiet)));
    // A little noise hides the bands that dark gradients get.
    light = max(light + (random(px) - 0.5) / 255.0, 0.0);
    return float4(light, 0.0);
}

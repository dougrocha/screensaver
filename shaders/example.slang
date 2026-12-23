// A start for a scene of your own: soft bands of the accent colour that drift across the screen.

#include "screensaver.slang"

[shader("fragment")]
float4 fragment_main(float4 position : SV_Position) : SV_Target {
    let p = position.xy / pc.resolution.y;
    let wave = sin(p.x * 3.0 + pc.time * 0.2) + sin(p.y * 4.0 + p.x * 2.0 - pc.time * 0.15);
    var light = 0.25 * smoothstep(0.0, 2.0, wave);

    // Darker around the clock, so that it stays readable.
    light *= lerp(0.2, 1.0, smoothstep(0.7, 1.5, length((position.xy - pc.clock) / pc.quiet)));
    // The colour is added to the screen, over the clock too. Keep alpha at 0.
    return float4(pc.color.rgb * light, 0.0);
}

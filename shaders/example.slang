#include "screensaver.slang"

[shader("fragment")]
float4 fragment_main(float4 position : SV_Position) : SV_Target {
    let p = position.xy / pc.resolution.y;
    let wave = sin(p.x * 3.0 + pc.time * 0.2) + sin(p.y * 4.0 + p.x * 2.0 - pc.time * 0.15);
    var light = 0.25 * smoothstep(0.0, 2.0, wave);

    light *= lerp(0.2, 1.0, smoothstep(0.7, 1.5, length((position.xy - pc.clock) / pc.clock_radii)));
    return added_light(pc.color.rgb * light);
}

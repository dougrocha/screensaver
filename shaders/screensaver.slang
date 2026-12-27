// What every scene shader includes: its inputs, and the triangle that covers the screen.

struct Push {
    float2 resolution;
    float2 clock;       // centre of the clock, in pixels
    float2 clock_radii; // radii of an ellipse around it to keep dark, so that it stays readable
    float time;         // seconds since the start
    float line_width;   // a thin line on this screen, in pixels
    float4 color;       // the theme's accent
};

[[vk_push_constant]] Push pc;

[shader("vertex")]
float4 vertex_main(uint vertex_index : SV_VertexID) : SV_Position {
    let corner = float2(float((vertex_index << 1) & 2), float(vertex_index & 2));
    return float4(corner * 2.0 - 1.0, 0.0, 1.0);
}

// What fragment_main returns: light added to the background, under the clock.
float4 added_light(float3 light) {
    return float4(light, 0.0);
}

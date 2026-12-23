// What every scene shader includes: its inputs, and the triangle that covers the screen.
// Push matches the struct in src/drawing/shader_scene.odin.

struct Push {
    float2 resolution;
    float2 clock;       // centre of the clock, in pixels
    float2 quiet;       // radii of the ellipse around it where the lines fade
    float time;         // seconds since the start
    float line_width;   // a thin line on this screen, in pixels
    float4 color;       // the theme's accent
};

[[vk_push_constant]] Push pc;

[shader("vertex")]
float4 vertex_main(uint vertex_index : SV_VertexID) : SV_Position {
    // One triangle that covers the target.
    let corner = float2(float((vertex_index << 1) & 2), float(vertex_index & 2));
    return float4(corner * 2.0 - 1.0, 0.0, 1.0);
}

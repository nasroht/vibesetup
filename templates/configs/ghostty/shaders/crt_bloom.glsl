// ==============================================================================
// Ghostty Custom Shader: Subtle Phosphor Bloom + Ultra-Fine Scanline Polish
// Optional shader that adds warm CRT phosphor bloom without distorting text.
// ==============================================================================

void mainImage(out vec4 fragColor, in vec2 fragCoord) {
    vec2 uv = fragCoord.xy / iResolution.xy;
    vec4 base = texture(iChannel0, uv);

    // 4-tap subtle phosphor bloom around bright glyphs
    vec2 px = 1.25 / iResolution.xy;
    vec3 bloom = (
        texture(iChannel0, uv + vec2( px.x,  px.y)).rgb +
        texture(iChannel0, uv + vec2(-px.x,  px.y)).rgb +
        texture(iChannel0, uv + vec2( px.x, -px.y)).rgb +
        texture(iChannel0, uv + vec2(-px.x, -px.y)).rgb
    ) * 0.25;

    float luma = dot(bloom, vec3(0.299, 0.587, 0.114));
    vec3 finalRgb = base.rgb + max(bloom - 0.18, 0.0) * 0.22 * smoothstep(0.15, 0.9, luma);

    // Very subtle ProMotion scanline modulation (2.5% depth)
    float scanline = 0.985 + 0.015 * sin(fragCoord.y * 3.14159);
    fragColor = vec4(finalRgb * scanline, base.a);
}

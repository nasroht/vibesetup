// ==============================================================================
// Ghostty Custom Shader: Catppuccin Mocha Neon Cursor Blaze + Soft Cursor Glow
// Renders a smooth 120fps Mauve -> Sapphire comet trail on cursor jumps.
// ==============================================================================

float getSdfRectangle(in vec2 p, in vec2 xy, in vec2 b) {
    vec2 d = abs(p - xy) - b;
    return length(max(d, 0.0)) + min(max(d.x, d.y), 0.0);
}

float seg(in vec2 p, in vec2 a, in vec2 b, inout float s, float d) {
    vec2 e = b - a;
    vec2 w = p - a;
    vec2 proj = a + e * clamp(dot(w, e) / max(dot(e, e), 1e-6), 0.0, 1.0);
    float segd = dot(p - proj, p - proj);
    d = min(d, segd);

    float c0 = step(0.0, p.y - a.y);
    float c1 = 1.0 - step(0.0, p.y - b.y);
    float c2 = 1.0 - step(0.0, e.x * w.y - e.y * w.x);
    float allCond = c0 * c1 * c2;
    float noneCond = (1.0 - c0) * (1.0 - c1) * (1.0 - c2);
    float flip = mix(1.0, -1.0, step(0.5, allCond + noneCond));
    s *= flip;
    return d;
}

float getSdfParallelogram(in vec2 p, in vec2 v0, in vec2 v1, in vec2 v2, in vec2 v3) {
    float s = 1.0;
    float d = dot(p - v0, p - v0);
    d = seg(p, v0, v3, s, d);
    d = seg(p, v3, v2, s, d);
    d = seg(p, v2, v1, s, d);
    d = seg(p, v1, v0, s, d);
    return s * sqrt(d);
}

vec2 norm(vec2 value, float isPosition) {
    return (value * 2.0 - (iResolution.xy * isPosition)) / iResolution.y;
}

float ease(float x) {
    return pow(1.0 - x, 3.0);
}

const vec4 TRAIL_COLOR = vec4(0.796, 0.651, 0.969, 1.0);       // Catppuccin Mauve (#cba6f7)
const vec4 TRAIL_ACCENT = vec4(0.537, 0.706, 0.980, 1.0);      // Catppuccin Sapphire (#89b4fa)
const float DURATION = 0.22;

void mainImage(out vec4 fragColor, in vec2 fragCoord) {
    fragColor = texture(iChannel0, fragCoord.xy / iResolution.xy);

    vec2 vu = norm(fragCoord, 1.0);
    vec2 offsetFactor = vec2(-0.5, 0.5);

    vec4 currentCursor = vec4(norm(iCurrentCursor.xy, 1.0), norm(iCurrentCursor.zw, 0.0));
    vec4 previousCursor = vec4(norm(iPreviousCursor.xy, 1.0), norm(iPreviousCursor.zw, 0.0));

    vec2 centerCC = currentCursor.xy - (currentCursor.zw * offsetFactor);
    vec2 centerCP = previousCursor.xy - (previousCursor.zw * offsetFactor);

    float vertexFactor = step(
        (currentCursor.x - previousCursor.x) * (currentCursor.y - previousCursor.y),
        0.0
    );
    float invVertexFactor = 1.0 - vertexFactor;

    vec2 v0 = vec2(currentCursor.x + currentCursor.z * vertexFactor, currentCursor.y - currentCursor.w);
    vec2 v1 = vec2(currentCursor.x + currentCursor.z * invVertexFactor, currentCursor.y);
    vec2 v2 = vec2(previousCursor.x + currentCursor.z * invVertexFactor, previousCursor.y);
    vec2 v3 = vec2(previousCursor.x + currentCursor.z * vertexFactor, previousCursor.y - previousCursor.w);

    float sdfCurrentCursor = getSdfRectangle(vu, centerCC, currentCursor.zw * 0.5);
    float sdfTrail = getSdfParallelogram(vu, v0, v1, v2, v3);

    float progress = clamp((iTime - iTimeCursorChange) / DURATION, 0.0, 1.0);
    float easedProgress = ease(progress);
    float lineLength = distance(centerCC, centerCP);

    if (progress < 1.0 && lineLength > 0.005) {
        float fade = clamp(distance(vu, centerCC) / max(lineLength, 1e-4), 0.0, 1.0);
        vec4 blazeColor = mix(TRAIL_COLOR, TRAIL_ACCENT, fade);
        float trailAlpha = (1.0 - smoothstep(-0.002, 0.012, sdfTrail)) * easedProgress * 0.65;
        fragColor = mix(fragColor, vec4(blazeColor.rgb, fragColor.a), trailAlpha);
    }

    // Subtle soft neon halo around active cursor
    float halo = exp(-max(sdfCurrentCursor, 0.0) * 140.0) * 0.14;
    fragColor.rgb += TRAIL_COLOR.rgb * halo;
}

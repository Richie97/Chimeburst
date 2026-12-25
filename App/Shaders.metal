#include <metal_stdlib>
using namespace metal;

// These match ShaderTypes.swift, field for field.
struct SceneUniforms { float2 size; float2 hub; float scale; float glow; float pressure; float time; float4 inner; float4 outer; };
struct BeadPoint { float2 at; float size; float heat; float4 color; float light; float kind; float2 unused; };
struct RingPoint { float2 at; float side; float gold; };
struct Patch { float2 at; float2 extent; float angle; float kind; float a; float b; float4 color; };

static float4 place(float2 p, constant SceneUniforms &scene) {
    return float4(p.x / scene.size.x * 2 - 1, 1 - p.y / scene.size.y * 2, 0, 1);
}
static float2 corner(uint id) { return float2((id & 1) ? 1.0 : -1.0, (id & 2) ? 1.0 : -1.0); }

// Coverage of a shape whose edge is at d = 0, softened over about one pixel.
static float cover(float d, float scale) { return saturate(0.5 - d * scale * 0.7); }

// MARK: Ground

struct GroundOut { float4 position [[position]]; float2 at; };

vertex GroundOut groundVertex(uint id [[vertex_id]], constant SceneUniforms &scene [[buffer(0)]]) {
    GroundOut out;
    float2 c = corner(id);
    out.position = float4(c, 0, 1);
    out.at = float2(c.x * 0.5 + 0.5, 0.5 - c.y * 0.5) * scene.size - scene.hub;
    return out;
}

fragment float4 groundFragment(GroundOut in [[stage_in]], constant SceneUniforms &scene [[buffer(0)]]) {
    float d = length(in.at) / 210;
    float3 color = mix(scene.inner.rgb, scene.outer.rgb, smoothstep(0.0, 2.1, d));
    color += float3(0.30, 0.07, 0.03) * scene.glow * scene.glow * (1 - smoothstep(0.6, 1.7, d)) * 0.55;
    float grain = fract(sin(dot(in.position.xy, float2(12.9898, 78.233))) * 43758.5453) - 0.5;
    return float4(color + grain * 0.01, 1);
}

// MARK: Ring

struct RingOut { float4 position [[position]]; float side; float gold; };

vertex RingOut ringVertex(uint id [[vertex_id]], constant SceneUniforms &scene [[buffer(0)]], const device RingPoint *points [[buffer(1)]]) {
    RingOut out;
    out.position = place(points[id].at + scene.hub, scene);
    out.side = points[id].side;
    out.gold = points[id].gold;
    return out;
}

fragment float4 ringFragment(RingOut in [[stage_in]], constant SceneUniforms &scene [[buffer(0)]]) {
    float d = abs(in.side) * 13;
    float gold = smoothstep(0.25, 0.75, in.gold);
    float hot = scene.pressure;
    float3 color = mix(float3(1.0, 0.94, 0.86), float3(1.0, 0.23, 0.11), smoothstep(0.35, 1.0, hot));
    color = mix(color, float3(1.0, 0.79, 0.24), gold);
    float width = mix(1 + hot * 0.9, 3.6, gold);
    float line = cover(d - width, scene.scale);
    float glow = 1 - smoothstep(0.0, 13.0, d);
    float light = line + glow * glow * (0.16 + 0.55 * hot * hot + 0.5 * gold) * (1 - line);
    float crack = smoothstep(0.25, 0.75, -in.gold); // no line here, only a red glow that flickers
    float flicker = 0.75 + 0.25 * sin(scene.time * 9);
    float3 lit = mix(color * light, float3(1.0, 0.20, 0.16) * glow * 0.45 * flicker, crack);
    return float4(lit, line * 0.9 * (1 - crack));
}

// MARK: Beads

struct BeadOut { float4 position [[position]]; float size [[point_size]]; float3 color; float heat; float light [[flat]]; float kind [[flat]]; float time [[flat]]; };

vertex BeadOut beadVertex(uint id [[vertex_id]], constant SceneUniforms &scene [[buffer(0)]], const device BeadPoint *beads [[buffer(1)]]) {
    BeadPoint bead = beads[id];
    BeadOut out;
    out.position = place(bead.at + scene.hub, scene);
    float spread = bead.kind < 0.5 ? 2.9 : bead.kind < 1.5 ? 1.3 : 1.7;
    out.size = min(511.0, bead.size * scene.scale * spread);
    out.color = bead.color.rgb;
    out.heat = bead.heat;
    out.light = bead.light;
    out.kind = bead.kind;
    out.time = scene.time;
    return out;
}

static float bar(float2 p, float2 a, float2 b, float width) {
    float2 along = b - a;
    float t = saturate(dot(p - a, along) / dot(along, along));
    return length(p - a - along * t) - width;
}

// The sign on a special bead: below 0 inside it. The bead's own edge is at length 1.
static float glyph(float2 p, int kind) {
    if (kind == 0) { // spare: a plus
        return min(bar(p, float2(-0.42, 0), float2(0.42, 0), 0.12), bar(p, float2(0, -0.42), float2(0, 0.42), 0.12));
    }
    if (kind == 1) { // comet: a ball with a tail
        float tail = bar(p, float2(-0.5, 0.42), float2(0.1, -0.08), 0.07);
        return min(length(p - float2(0.18, -0.15)) - 0.28, tail);
    }
    if (kind == 2) { // prism: a triangle
        float2 a = float2(0, -0.48), b = float2(0.46, 0.34), c = float2(-0.46, 0.34);
        return min(bar(p, a, b, 0.09), min(bar(p, b, c, 0.09), bar(p, c, a, 0.09)));
    }
    if (kind == 3) { // spark: a star with four points
        float2 q = abs(p);
        return pow(q.x + 0.001, 0.55) + pow(q.y + 0.001, 0.55) - 0.78;
    }
    if (kind == 4) { // magnet: a horseshoe
        float bow = p.y < 0.02 ? abs(length(p - float2(0, 0.02)) - 0.32) - 0.12 : 1;
        float legs = min(bar(p, float2(-0.32, 0.02), float2(-0.32, 0.40), 0.12), bar(p, float2(0.32, 0.02), float2(0.32, 0.40), 0.12));
        return min(bow, legs);
    }
    if (kind == 5) { // breaker: a diamond
        float2 q = abs(p);
        return (q.x + q.y - 0.52) * 0.7;
    }
    // twin: two bars
    return min(bar(p, float2(-0.2, -0.36), float2(-0.2, 0.36), 0.11), bar(p, float2(0.2, -0.36), float2(0.2, 0.36), 0.11));
}

fragment float4 beadFragment(BeadOut in [[stage_in]], float2 where [[point_coord]]) {
    float2 u = where * 2 - 1;
    if (in.kind > 1.5) { // a special bead: dark glass, a bright rim and its sign
        u *= 1.7;
        float d = length(u);
        float soft = 9;
        float body = saturate((1 - d) * soft + 0.5);
        float rim = saturate((0.11 - abs(d - 0.9)) * soft + 0.5);
        float mark = saturate(0.5 - glyph(u, int(in.kind - 1.5)) * soft);
        float3 bright = mix(in.color, float3(1.0), 0.25 + in.heat * 0.5);
        float3 color = mix(in.color * 0.16, bright, max(rim, mark));
        float pulse = 0.75 + 0.25 * sin(in.time * 4);
        float glow = saturate(1 - (d - 1) / 0.7) * (1 - body);
        return float4((color * body + in.color * glow * glow * 0.55 * pulse) * in.light, body * 0.97);
    }
    if (in.kind > 0.5) {
        float d = length(u) * 1.3;
        float body = saturate((1 - d) * 7);
        float3 color = float3(0.20, 0.16, 0.26) + in.color * smoothstep(0.66, 0.9, d) * 0.8;
        color += 0.22 * (1 - smoothstep(0.0, 0.5, length(u - float2(-0.25, -0.3))));
        return float4(color * body * in.light, body);
    }
    u *= 2.9;
    float d = length(u);
    float core = saturate((1 - d) * 3.2);
    float3 color = mix(in.color, float3(1.0, 0.96, 0.9), in.heat * 0.8);
    color += (1 - in.heat) * 0.5 * (1 - smoothstep(0.0, 0.55, length(u - float2(-0.25, -0.3))));
    color *= 0.82 + 0.3 * (1 - smoothstep(0.0, 1.0, d));
    float glow = max(0.0, 1 - d / 2.9);
    glow = glow * glow * (0.13 + 0.5 * in.heat);
    float3 halo = mix(in.color, float3(1.0), in.heat * 0.35) * glow * (1 - core * 0.6);
    return float4((color * core + halo) * in.light, core * 0.95 * in.light);
}

// MARK: Arms, hub, ripples and light

struct ShapeOut { float4 position [[position]]; float2 at; float kind [[flat]]; float a [[flat]]; float b [[flat]]; float4 color [[flat]]; };

vertex ShapeOut shapeVertex(uint id [[vertex_id]], uint which [[instance_id]], constant SceneUniforms &scene [[buffer(0)]], const device Patch *shapes [[buffer(1)]]) {
    Patch shape = shapes[which];
    ShapeOut out;
    float2 p = corner(id) * shape.extent;
    float c = cos(shape.angle), s = sin(shape.angle);
    out.position = place(shape.at + scene.hub + float2(p.x * c - p.y * s, p.x * s + p.y * c), scene);
    out.at = p;
    out.kind = shape.kind;
    out.a = shape.a;
    out.b = shape.b;
    out.color = shape.color;
    return out;
}

fragment float4 shapeFragment(ShapeOut in [[stage_in]], constant SceneUniforms &scene [[buffer(0)]]) {
    float2 q = in.at;
    float3 tint = in.color.rgb;
    float strength = in.color.a;
    if (in.kind < 0.5) { // an arm: a rounded gold bar from a to b, on a thin stem from the hub
        float x = clamp(q.x, in.a, in.b);
        float t = (x - in.a) / (in.b - in.a);
        float width = mix(3.1, 5.0, t);
        float d = length(float2(q.x - x, q.y)) - width;
        float v = q.y / width;
        float3 metal = mix(float3(0.62, 0.36, 0.13), float3(1.0, 0.86, 0.56), 1 - smoothstep(-0.55, 1.0, v));
        metal += (1 - smoothstep(0.0, 0.34, abs(v + 0.42))) * 0.55;
        metal *= mix(0.8, 1.08, t);
        float body = cover(d, scene.scale);
        float stem = cover(abs(q.y) - 0.5, scene.scale) * step(5.0, q.x) * step(q.x, in.a) * 0.45;
        float4 color = float4(metal, 1) * body;
        color += float4(tint, 1) * stem * (1 - color.a);
        color.rgb += float3(1.0, 0.75, 0.35) * (1 - smoothstep(0.0, 12.0, d)) * 0.10 * (1 - body);
        return color * strength;
    }
    if (in.kind < 1.5) { // a ripple of radius a
        float d = abs(length(q) - in.a);
        float line = cover(d - in.b, scene.scale);
        return float4(tint * strength * (line + (1 - smoothstep(0.0, 14.0, d)) * 0.22), line * strength * 0.5);
    }
    if (in.kind < 2.5) { // light that fades out at radius a and only ever adds
        float g = max(0.0, 1 - length(q) / in.a);
        return float4(tint * g * g * strength, 0);
    }
    float d = length(q); // the hub, radius a
    float body = cover(d - in.a, scene.scale) * 0.9;
    float rim = cover(abs(d - in.a) - 0.9, scene.scale) * 0.9;
    return float4(float3(0.09, 0.05, 0.11) * body + tint * rim, max(body, rim));
}

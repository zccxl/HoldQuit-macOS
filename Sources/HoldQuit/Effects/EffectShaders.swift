/// 运行时编译的着色器。命令行的 swift build 不处理 .metal 文件，所以写成字符串。
///
/// 每个图形都是一个四边形，形状由 `kind` 决定；坐标以动画中心为原点，单位是点，y 向下。
enum EffectShaders {
    static let source = """
    #include <metal_stdlib>
    using namespace metal;

    struct Quad {
        float2 center, axisX, axisY;
        uint kind, additive;
        float4 color, p, q;
    };
    struct Vertex { float2 position, uv; float alpha, pad; };
    struct Frame { float halfSide, pixel; };

    // 每个实例的尺寸和材质只在顶点阶段读取，片元直接使用平坦插值的结果。
    struct QuadOut {
        float4 position [[position]];
        float2 uv;
        uint kind [[flat]], additive [[flat]];
        float2 extent [[flat]];
        float4 color [[flat]], p [[flat]], q [[flat]];
    };
    struct TriangleOut { float4 position [[position]]; float2 uv; float alpha; };

    // 第二个输出只提供混合用的透明度：叠加发光时为 0，底下的颜色不被遮住。
    struct Pixel {
        float4 color [[color(0), index(0)]];
        float4 cover [[color(0), index(1)]];
    };

    constexpr sampler smooth(filter::linear, mip_filter::linear, address::clamp_to_zero);

    vertex QuadOut quadVertex(uint v [[vertex_id]], uint i [[instance_id]],
                              const device Quad *quads [[buffer(0)]], constant Frame &frame [[buffer(1)]]) {
        const float2 corners[4] = { {-1, -1}, {1, -1}, {-1, 1}, {1, 1} };
        const device Quad &q = quads[i];
        float2 uv = corners[v], at = q.center + uv.x * q.axisX + uv.y * q.axisY;
        return { float4(at.x / frame.halfSide, -at.y / frame.halfSide, 0, 1), uv, q.kind, q.additive,
                 float2(length(q.axisX), length(q.axisY)), q.color, q.p, q.q };
    }

    // 圆环和光轨只铺一条窄带，不铺整块方形，省下大量重复绘制。
    vertex QuadOut arcVertex(uint v [[vertex_id]], uint i [[instance_id]],
                             const device Quad *quads [[buffer(0)]], constant Frame &frame [[buffer(1)]]) {
        const float steps = 40;
        const device Quad &q = quads[i];
        float span = q.kind == 2 ? 2 * M_PI_F : q.p.z, a = span * float(v / 2) / steps;
        float thick = q.p.y + frame.pixel;
        float r = v % 2 ? (q.p.x + thick) / cos(span / steps / 2) : max(0.0, q.p.x - thick);
        float2 extent = float2(length(q.axisX), length(q.axisY));
        float2 uv = float2(cos(a), sin(a)) * r / extent;
        float2 at = q.center + uv.x * q.axisX + uv.y * q.axisY;
        return { float4(at.x / frame.halfSide, -at.y / frame.halfSide, 0, 1), uv, q.kind, q.additive,
                 extent, q.color, q.p, q.q };
    }

    static float edge(float distance, float pixel) { return saturate(0.5 - distance / pixel); }
    static float hash(float n) { return fract(sin(n * 127.1) * 43758.5453); }

    // 相邻像素取样位置会突变，不能让硬件自己挑贴图的缩放级别。
    static float detail(texture2d<float> icon, float size, float pixel) {
        return max(0.0, log2(icon.get_width() * pixel / size));
    }

    // 渐变很暗时 8 位颜色会出现色阶，加一点看不出的噪点打散。
    static float dither(float2 at) {
        return (fract(52.9829189 * fract(dot(at, float2(0.06711056, 0.00583715)))) - 0.5) / 255;
    }

    // p: 扭转角度、半径、放大程度、图标边长
    static float4 twirl(float2 uv, float4 p, float pixel, texture2d<float> icon) {
        float r = length(uv);
        if (r >= 1) return 0;
        float a = -p.x * pow(1 - r, 1.7), zoom = 1 - p.z * (1 - r);
        float2 v = uv * p.y / zoom;
        v = float2(v.x * cos(a) - v.y * sin(a), v.x * sin(a) + v.y * cos(a));
        return icon.sample(smooth, v + 0.5, level(detail(icon, p.w, pixel)));
    }

    // p: 进度、压扁程度、时间、图标边长；q: 四边形在图标尺寸下的半宽和半高
    static float4 television(float2 uv, float4 p, float4 q, float pixel, texture2d<float> icon) {
        float2 at = uv * q.xy;
        float grow = p.x * p.x, squash = p.y, time = p.z;
        float band = floor((at.y + 0.5) * 11), seed = floor(time * 34) * 13.7 + band;
        if (hash(seed) < 0.55) at.x -= (hash(seed + 0.37) - 0.5) * grow * 0.24;
        float split = 0.012 * p.x + 0.075 * grow;
        float2 shift = float2(split, -split * 0.105);
        level lod = level(detail(icon, p.w, pixel));
        float4 r = icon.sample(smooth, at + shift + 0.5, lod), g = icon.sample(smooth, at + 0.5, lod),
               b = icon.sample(smooth, at - shift + 0.5, lod);
        float4 c = float4(r.r, g.g, b.b, min(1.0, r.a + g.a + b.a));
        c.rgb = mix(c.rgb, float3(c.a), 0.14 * grow + 0.86 * squash);
        float line = step(fract(at.y / 0.02 + time * 6.7), 0.4) * 0.34 * p.x * (1 - squash);
        c.rgb *= 1 - line;
        float sweep = fract(time * 2.2) * 1.73 - 0.87 - at.y;
        if (sweep > 0 && sweep < 0.2) c.rgb = mix(c.rgb, float3(c.a), (1 - sweep / 0.2) * 0.35 * p.x * (1 - squash));
        return c;
    }

    static float hash2(float2 p) { return fract(sin(dot(p, float2(127.1, 311.7))) * 43758.5453); }
    static float noise(float2 p) {
        float2 i = floor(p), f = fract(p), u = f * f * (3 - 2 * f);
        return mix(mix(hash2(i), hash2(i + float2(1, 0)), u.x), mix(hash2(i + float2(0, 1)), hash2(i + 1), u.x), u.y);
    }
    static float fbm(float2 p) { return 0.55 * noise(p) + 0.3 * noise(p * 2.1 + 7) + 0.15 * noise(p * 4.3 + 19); }

    // 每一点烧到的先后：从下往上，边缘参差。
    static float burnOrder(float2 at) { return (0.5 - at.y) * 0.75 + fbm(at * 5 + 3) * 0.5; }

    // p: 烧到哪里、时间、火势、图标边长；q: 半宽和半高
    static float4 burn(float2 uv, float4 p, float4 q, float pixel, texture2d<float> icon) {
        float2 at = uv * q.xy;
        level lod = level(detail(icon, p.w, pixel));
        float4 c = icon.sample(smooth, at + 0.5, lod);
        float d = burnOrder(at) - p.x, alive = smoothstep(0.0, 0.015, d);
        c.rgb *= mix(0.06, 1.0, smoothstep(0.02, 0.2, d));
        c.rgb += mix(float3(1, 0.3, 0.03), float3(1, 0.92, 0.6), exp(-max(d, 0.0) * 70)) * exp(-max(d, 0.0) * 26) * c.a * p.z;
        c *= alive;
        if (p.z == 0) return c;
        // 第一层正是当前像素，沿用已经算过的燃烧次序。
        float fire = icon.sample(smooth, at + 0.5, level(2)).a * exp(-abs(d) * 20);
        float drift = (noise(float2(at.x * 5, at.y * 4 + p.y * 6)) - 0.5) * 0.5;
        for (int k = 1; k < 8; k++) {
            float rise = float(k) / 8;
            float2 from = at + float2(drift * rise, rise * 0.6);
            float alpha = icon.sample(smooth, from + 0.5, level(2)).a;
            // 透明的采样点不贡献火焰，略过多层噪声计算。
            if (alpha > 0) fire += alpha * exp(-abs(burnOrder(from) - p.x) * 20) * (1 - rise);
        }
        if (fire == 0) return c;
        // 按噪点侵蚀，火苗才会分叉、收尖
        float tongue = noise(float2(at.x * 9, at.y * 3.5 + p.y * 8)) * 0.7 + noise(float2(at.x * 19, at.y * 8 + p.y * 13)) * 0.3;
        fire = max(0.0, fire * 1.25 - tongue * 1.5) * p.z * 1.5 * smoothstep(1.0, 0.75, max(abs(uv.x), abs(uv.y)));
        float3 flame = float3(1.0, 0.42, 0.08) * fire + float3(0.5, 0.45, 0.25) * fire * fire * 0.7;
        return float4(c.rgb + flame, saturate(c.a + fire * 0.35));
    }

    // p: 两条切口的法线，只留两条都为正的一侧，法线为零表示还没切；q: 两条切口的亮度、图标边长
    static float4 piece(float2 uv, float4 p, float4 q, float pixel, texture2d<float> icon) {
        float2 at = uv * 0.5;
        float unit = pixel / q.z, a = dot(at, p.xy), b = dot(at, p.zw);
        float4 c = icon.sample(smooth, at + 0.5, level(detail(icon, q.z, pixel)));
        c.rgb += c.a * (exp(-max(a, 0.0) * 30) * q.x + exp(-max(b, 0.0) * 30) * q.y);
        return min(c, c.a) * saturate(0.5 + a / unit) * (any(p.zw != 0) ? saturate(0.5 + b / unit) : 1);
    }

    // p: 半长、摆幅、种子、粗细
    static float2 bolt(float2 uv, float2 at, float4 p) {
        float t = at.x / p.x, s = p.z * 17.3;
        float sway = (noise(float2(t * 3.5 + s, s)) - 0.5) * 1.5 + (noise(float2(t * 10 + s, s + 5)) - 0.5) * 0.8
                   + (noise(float2(t * 27 + s, s + 9)) - 0.5) * 0.4;
        float d = abs(at.y - sway * p.y * (1 - t * t));
        float ends = saturate((1 - abs(t)) * 9) * smoothstep(1.0, 0.6, abs(uv.y));
        return float2(min(1.0, pow(p.w / (d + p.w * 0.6), 1.35)), saturate(1.4 - d / p.w)) * ends;
    }

    // 从中心向外拉出残影，蓝在外、红在内。p: 拉伸、亮度、无、图标边长；q: 半宽和半高
    static float4 warp(float2 uv, float2 screen, float4 p, float4 q, float pixel, texture2d<float> icon) {
        float2 at = uv * q.xy;
        float jitter = dither(screen) * 255 + 0.5, lod = detail(icon, p.w, pixel) + p.x * 1.5;
        float4 sum = 0;
        float3 total = 0;
        float cover = 0;
        for (int k = 0; k < 16; k++) {
            float u = (float(k) + jitter) / 16;
            float weight = pow(1 - u, 1.8);
            float3 w = mix(float3(1), float3(1.45 - u, 1.0, 0.55 + u), min(1.0, p.x * 2)) * weight;
            float4 c = icon.sample(smooth, at / (1 + p.x * u) + 0.5, level(lod));
            sum += float4(c.rgb * w, c.a * weight);
            cover += weight;
            total += w;
        }
        return float4(sum.rgb / total, sum.a / cover) * float4(float3(1 + p.y), 1);
    }

    // 液面以下是染了色的图标，以上褪成灰色。p: 液面高度、时间、波浪大小、图标边长；fresh: 褪色的程度
    static float4 liquid(float2 uv, float4 p, float fresh, float3 tint, float pixel, texture2d<float> icon) {
        float2 at = uv * 0.5;
        float4 c = icon.sample(smooth, at + 0.5, level(detail(icon, p.w, pixel)));
        float wave = sin(at.x * 11 + p.y * 13) * 0.6 + sin(at.x * 21 - p.y * 17) * 0.4;
        float other = sin(at.x * 9 - p.y * 11 + 2) * 0.6 + sin(at.x * 17 + p.y * 15) * 0.4;
        float front = at.y - p.x - wave * 0.034 * p.z, back = at.y - p.x - other * 0.04 * p.z + 0.025;
        float unit = pixel / p.w;
        float3 dry = mix(c.rgb, float3(dot(c.rgb, float3(0.3, 0.6, 0.1)) * 0.38), fresh);
        float3 behind = mix(dry, tint * c.a, 0.6 * fresh);
        float3 wet = mix(c.rgb, tint * c.a * (1.1 - 0.35 * max(front, 0.0)), 0.6 * fresh);
        float3 color = mix(dry, behind, saturate(0.5 + back / unit));
        color = mix(color, wet, saturate(0.5 + front / unit));
        color += c.a * fresh * (0.9 * exp(-abs(front) * 95) + 0.3 * exp(-max(front, 0.0) * 14) * step(0.0, front));
        return float4(min(color, c.a), c.a);
    }

    // 翻滚的火球，由白到黄到红，最后剩下烟。p: 进度、时间
    static float4 fireball(float2 uv, float4 p) {
        float r = length(uv);
        if (r >= 1) return 0;
        float2 flow = uv * (3.4 - 1.3 * p.x) - float2(0, -p.x * 0.8);
        float n = fbm(flow + fbm(flow * 1.7 + p.y * 0.7) * 1.2), rim = smoothstep(1.0, 0.72, r);
        float heat = saturate((1.05 - r) * 1.5 + (n - 0.5) * 2.2 - p.x * 1.75 + 0.35) * rim;
        float smoke = saturate((1 - r) * 1.6 + (n - 0.5) * 2.4) * smoothstep(0.1, 0.4, p.x) * (1 - smoothstep(0.5, 1.0, p.x)) * rim * 0.6;
        float3 fire = mix(float3(0.75, 0.1, 0.01), float3(1, 0.48, 0.07), smoothstep(0.05, 0.4, heat));
        fire = mix(fire, float3(1, 0.93, 0.68), smoothstep(0.4, 0.95, heat));
        float cover = smoothstep(0.0, 0.22, heat), a = cover + smoke * (1 - cover);
        return float4(fire * cover + float3(0.11, 0.09, 0.09) * smoke * (1 - cover), a);
    }

    // p: 每边几格
    static float4 mosaic(float2 uv, float4 p, texture2d<float> icon) {
        float2 cell = (floor((uv * 0.5 + 0.5) * p.x) + 0.5) / p.x;
        float4 c = icon.sample(smooth, cell, level(log2(icon.get_width() / p.x)));
        return c.a > 0.5 ? float4(c.rgb / c.a, 1) : 0;
    }

    fragment Pixel arcFragment(QuadOut q [[stage_in]], constant Frame &frame [[buffer(1)]]) {
        float2 at = q.uv * q.extent;
        float a = 0;
        switch (q.kind) {
        case 2: a = edge(abs(length(at) - q.p.x) - q.p.y, frame.pixel); break;           // 圆环
        case 3: {                                                                        // 光轨
            float turn = atan2(at.y, at.x);
            if (turn < 0) turn += 2 * M_PI_F;
            float f = turn / q.p.z;
            if (f <= 1) a = edge(abs(length(at) - q.p.x) - q.p.y, frame.pixel)
                          * (f < 0.6 ? 0.45 * f / 0.6 : mix(0.45, 1.0, (f - 0.6) / 0.4));
            break;
        }
        case 15: {                                                                       // 进度环
            float turn = atan2(at.y, at.x);
            if (turn < 0) turn += 2 * M_PI_F;
            float d = abs(length(at) - q.p.x);
            a = q.p.w > 0 ? pow(saturate(1 - d / q.p.y), 2.0) : edge(d - q.p.y, frame.pixel);
            if (q.p.w > 0 && q.p.z < 6.2) a *= saturate(turn / 0.2);                    // 柔光的起点别切得太齐
            float4 out = float4(mix(q.color.rgb, q.q.rgb, saturate(turn / q.p.z)) * a, a) * q.color.a;
            return { out, float4(q.additive ? 0 : out.a) };
        }
        }
        a *= q.color.a;
        return { float4(q.color.rgb * a, a), float4(q.additive ? 0 : a) };
    }

    // 大面积的光晕和阴影走单独的管线，避免图标采样和多层噪声的寄存器开销。
    fragment Pixel shapeFragment(QuadOut q [[stage_in]], constant Frame &frame [[buffer(1)]]) {
        float2 at = q.uv * q.extent;
        float2 soft = fwidth(q.uv);
        float r = length(q.uv), a = 0;
        switch (q.kind) {
        case 0: a = r < 1 ? pow(1 - r, 2.4) : 0; break;                                  // 光晕
        case 1: a = r < 1 ? 0.72 * pow(cos(r * M_PI_2_F), 2) : 0; break;                 // 压暗背景
        case 4: a = edge(length(float2(max(abs(at.x) - q.p.x, 0.0), at.y)) - q.p.y, frame.pixel); break;  // 线条
        case 5: a = edge(length(at) - q.p.x, frame.pixel); break;                        // 圆点
        case 6: a = 1; break;                                                            // 方块
        case 7: {                                                                        // 圆角矩形的柔光或投影
            float2 d = abs(at) - q.p.x + q.p.y;
            float s = length(max(d, 0.0)) + min(max(d.x, d.y), 0.0) - q.p.y;
            a = 1 - smoothstep(-q.p.z, q.p.z, s);
            break;
        }
        case 16: a = saturate((1 - abs(q.uv.x)) / soft.x) * saturate((1 - abs(q.uv.y)) / soft.y); break;  // 斜格
        }
        a *= q.color.a;
        if (a > 0 && (q.kind == 0 || q.kind == 1 || q.kind == 7)) a = saturate(a + dither(q.position.xy));
        return { float4(q.color.rgb * a, a), float4(q.additive ? 0 : a) };
    }

    fragment Pixel effectFragment(QuadOut q [[stage_in]], constant Frame &frame [[buffer(1)]],
                                  texture2d<float> icon [[texture(0)]]) {
        float2 at = q.uv * q.extent;
        float4 out = 0;
        switch (q.kind) {
        case 8: out = icon.sample(smooth, q.uv * 0.5 + 0.5); break;                             // 图标
        case 9: out = twirl(q.uv, q.p, frame.pixel, icon); break;                               // 漩涡
        case 10: out = television(q.uv, q.p, q.q, frame.pixel, icon); break;                    // 错位画面
        case 11: out = burn(q.uv, q.p, q.q, frame.pixel, icon); break;                          // 燃烧
        case 12: out = piece(q.uv, q.p, q.q, frame.pixel, icon); break;                         // 切开的一块
        case 13: {                                                                              // 闪电
            float2 light = bolt(q.uv, at, q.p);
            out = float4(mix(q.color.rgb, float3(1), light.y) * light.x, light.x); break;
        }
        case 14: out = warp(q.uv, q.position.xy, q.p, q.q, frame.pixel, icon); break;           // 拉伸残影
        case 17: out = liquid(q.uv, q.p, q.q.x, q.color.rgb, frame.pixel, icon); break;         // 液面
        case 18: out = fireball(q.uv, q.p); break;                                              // 火球
        case 19: out = mosaic(q.uv, q.p, icon); break;                                          // 马赛克
        }
        out.rgb = mix(out.rgb, float3(out.a), q.q.w);
        out *= q.color.a;
        return { out, float4(q.additive ? 0 : out.a) };
    }

    struct Dust { float progress, time, size, fade; };

    // 图标切成小方块，位置全部由显卡算。
    vertex TriangleOut dustVertex(uint v [[vertex_id]], uint i [[instance_id]], constant Dust &dust [[buffer(0)]],
                                  constant Frame &frame [[buffer(1)]]) {
        const uint n = 72;
        const float2 corners[4] = { {-1, -1}, {1, -1}, {-1, 1}, {1, 1} };
        float2 home = (float2(i % n, i / n) + 0.5) / n - 0.5;
        float chance = hash2(home * 91), other = hash2(home * 53 + 4);
        float start = (0.5 - home.x) * 0.52 + (home.y + 0.5) * 0.2 + fbm(home * 6) * 0.3 + chance * 0.08;
        float age = saturate((dust.progress - start) / 0.55), away = pow(age, 1.6);
        float2 swirl = float2(noise(home * 5 + float2(dust.time * 0.8, 3)), noise(home * 5 + float2(9, dust.time * 0.8))) - 0.5;
        float2 at = home + float2(1.35 + chance * 0.8, -0.75 - other * 0.55) * away + swirl * 1.1 * age;
        float reach = 0.5 / n * (age > 0 ? mix(1.05, 0.3 + chance * 0.4, age) : 1.0);
        at = (at + corners[v] * reach) * dust.size;
        return { float4(at.x / frame.halfSide, -at.y / frame.halfSide, 0, 1), home + corners[v] * 0.5 / n + 0.5,
                 (1 - smoothstep(0.45, 1.0, age)) * dust.fade };
    }

    vertex TriangleOut triangleVertex(uint v [[vertex_id]], const device Vertex *vertices [[buffer(0)]],
                                      constant Frame &frame [[buffer(1)]]) {
        const device Vertex &p = vertices[v];
        return { float4(p.position.x / frame.halfSide, -p.position.y / frame.halfSide, 0, 1), p.uv, p.alpha };
    }

    fragment Pixel triangleFragment(TriangleOut in [[stage_in]], texture2d<float> icon [[texture(0)]]) {
        float4 c = icon.sample(smooth, in.uv) * in.alpha;
        return { c, float4(c.a) };
    }
    """
}

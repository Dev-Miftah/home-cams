import 'dart:io';

import 'night_filter.dart';

// media_kit's bundled FFmpeg ships without lavfi filters (no curves/unsharp/
// hqdn3d…), so the night filter runs as an mpv user shader on the GPU instead.
abstract final class NightShader {
  static String source(NightPreset preset) {
    final t = preset.tuning;
    final pts = [(0.0, 0.0), ...t.curve, if (t.curve.last.$1 < 1.0) (1.0, 1.0)];
    final curve = StringBuffer();
    for (var i = 1; i < pts.length; i++) {
      final (x0, y0) = pts[i - 1];
      final (x1, y1) = pts[i];
      curve.writeln('    if (x <= ${_f(x1)}) return mix(${_f(y0)}, ${_f(y1)}, (x - ${_f(x0)}) / ${_f(x1 - x0)});');
    }
    curve.writeln('    return ${_f(pts.last.$2)};');

    return '''
//!HOOK MAIN
//!BIND HOOKED
//!DESC Home Cams night filter (${preset.label})

#define BLACK ${_f(t.black)}
#define WHITE ${_f(t.white)}
#define CLARITY ${_f(t.clarity)}
#define SHARPEN ${_f(t.sharpen)}
#define DENOISE ${_f(t.denoise)}

float levels(float x) { return clamp((x - BLACK) / (WHITE - BLACK), 0.0, 1.0); }

float curve(float x) {
$curve}

float tone(float x) { return curve(levels(x)); }
float luma(vec3 c) { return dot(c, vec3(0.299, 0.587, 0.114)); }
float L(vec2 o) { return luma(HOOKED_texOff(o).rgb); }

vec4 hook() {
    vec4 c = HOOKED_tex(HOOKED_pos);
    float y = luma(c.rgb);

    // 3x3 neighbourhood: edge-aware denoise + local mean for fine sharpening.
    float acc = 0.0, wsum = 0.0, box = 0.0;
    for (int i = -1; i <= 1; i++) {
        for (int j = -1; j <= 1; j++) {
            float v = L(vec2(float(i), float(j)));
            float d = v - y;
            float spatial = (i == 0 && j == 0) ? 1.0 : ((i == 0 || j == 0) ? 0.6 : 0.4);
            float w = exp(-d * d * 180.0) * spatial;
            acc += w * v;
            wsum += w;
            box += v;
        }
    }
    float yd = mix(y, acc / wsum, DENOISE);
    box /= 9.0;

    // Two rings (3 px and 6 px) approximate a wide blur for local contrast.
    float wide = 0.0;
    for (int k = 0; k < 12; k++) {
        float a = float(k) * 0.5235988;
        vec2 dir = vec2(cos(a), sin(a));
        wide += L(dir * 6.0) + L(dir * 3.0);
    }
    wide = (wide + box * 6.0) / 30.0;

    float t = tone(yd);
    float clar = t + CLARITY * (t - tone(wide));
    // Capped so sharpening never rings around bright IR-lit leaves.
    float sharp = clamp(SHARPEN * (t - tone(box)), -0.08, 0.08);
    float outY = clamp(clar + sharp, 0.0, 1.0);

    vec3 shifted = c.rgb + (yd - y);
    vec3 base = vec3(tone(shifted.r), tone(shifted.g), tone(shifted.b));
    return vec4(clamp(base + (outY - luma(base)), 0.0, 1.0), c.a);
}
''';
  }

  static final _paths = <NightPreset, String>{};

  // One small file per preset in the app's temp folder, rewritten each launch.
  static Future<String> pathFor(NightPreset preset) async {
    final cached = _paths[preset];
    if (cached != null) return cached;
    final file = File('${Directory.systemTemp.path}/homecams_night_${preset.name}.glsl');
    await file.writeAsString(source(preset), flush: true);
    return _paths[preset] = file.path;
  }

  static String _f(double v) => v.toStringAsFixed(4);
}

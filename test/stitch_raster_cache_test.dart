import 'dart:io';
import 'dart:ui' as ui;

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:maa_design_stitch_viewer/app/services/stitch_parser_service.dart';
import 'package:maa_design_stitch_viewer/features/viewer/presentation/rendering/stitch_raster_cache.dart';
import 'package:maa_design_stitch_viewer/features/viewer/presentation/rendering/stitch_renderer.dart';

void main() {
  testWidgets('raster cache: base, playback forward/back and zoom detail',
      (tester) async {
    final bytes = File('DST/14501.DST').readAsBytesSync();
    final design = StitchParserService.decodeBytes(bytes,
        fileName: '14501.DST', filePath: '14501.DST');
    final cache = StitchRasterCache(StitchRenderer(design));
    final style = StitchRenderStyle(entries: design.threads);
    final total = design.stitches.length;

    void paintOnce(int limit) {
      final rec = ui.PictureRecorder();
      cache.paint(Canvas(rec), style, limit);
      rec.endRecording().dispose();
    }

    final ppm = cache.baseResolutionFor(1.0, 3);
    cache.ensureBase(style, ppm);
    expect(cache.basePixelsPerMm, ppm);
    // Bitmaps never exceed the safe GPU texture size.
    expect(cache.area.longestSide * ppm,
        lessThanOrEqualTo(StitchRasterCache.maxTextureSide + 1));
    paintOnce(total);

    // Same request again keeps the bitmap.
    cache.ensureBase(style, ppm * 1.1);
    expect(cache.basePixelsPerMm, ppm);

    // Playback forward in steps, then scrub back.
    for (final step in [0, 1500, 2000, 4100, 9000, total - 1]) {
      cache.ensureProgress(style, step);
      paintOnce(step);
    }
    cache.ensureProgress(style, 3000);
    paintOnce(3000);

    // Zoomed far in: a sharp detail tile appears; zoomed out it goes.
    final b = design.bounds;
    final view = Rect.fromCenter(center: b.center, width: 20, height: 40);
    expect(cache.updateDetail(style, view, ppm * 20, total), isTrue);
    expect(cache.updateDetail(style, view, ppm * 20, total), isFalse);
    paintOnce(total);
    expect(cache.updateDetail(style, b, ppm, total), isTrue);

    cache.dispose();
  });
}

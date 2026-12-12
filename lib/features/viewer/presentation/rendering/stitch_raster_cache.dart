import 'dart:math';
import 'dart:ui' as ui;

import 'package:flutter/material.dart';
import 'package:maa_design_stitch_viewer/features/viewer/presentation/rendering/stitch_renderer.dart';

/// Keeps the design as GPU bitmaps so the screen never re-draws every stitch
/// on every frame (which is what made pan, zoom and playback lag).
///
/// * **Base** — the whole design, drawn once at a resolution that looks
///   sharp at the fitted size. Panning and zooming only move this bitmap.
/// * **Detail** — after zooming in, the visible area re-drawn at screen
///   resolution and laid over the base, so close-ups stay crisp.
/// * **Progress** — during playback, a bitmap of every finished
///   [chunkSize] block; only the newest (unfinished) block is drawn as
///   vectors each frame.
///
/// Bitmaps are produced with [ui.Picture.toImageSync], which hands the
/// drawing work to the raster thread instead of blocking the UI thread.
class StitchRasterCache {
  StitchRasterCache(this.renderer);

  final StitchRenderer renderer;

  /// Needle positions per playback bitmap step.
  static const int chunkSize = 2000;

  /// Largest bitmap side; safe on every Android GPU we target.
  static const int maxTextureSide = 4096;

  /// Extra room around the stitch bounds for stroke widths and sequins.
  static const double marginMm = 3;

  ui.Image? _base;
  StitchRenderStyle? _baseStyle;
  double _basePpm = 0;

  ui.Image? _progress;
  StitchRenderStyle? _progressStyle;
  int _progressEnd = 0;

  ui.Image? _detail;
  StitchRenderStyle? _detailStyle;
  Rect _detailRect = Rect.zero;
  double _detailPpm = 0;
  int _detailLimit = -1;

  /// Design area in millimetres covered by the base bitmap.
  Rect get area => renderer.design.bounds.inflate(marginMm);

  int get length => renderer.length;

  double get basePixelsPerMm => _basePpm;

  /// Best base resolution for a view fitted at [fitPixelsPerMm] logical px
  /// per mm on a [devicePixelRatio] screen: 2× oversampled, capped so the
  /// bitmap fits in [maxTextureSide].
  double baseResolutionFor(double fitPixelsPerMm, double devicePixelRatio) {
    final cap = maxTextureSide / max(area.width, area.height);
    return min(fitPixelsPerMm * devicePixelRatio * 2, cap);
  }

  /// (Re)builds the base bitmap when the style changes or the wanted
  /// resolution moved far enough to matter.
  void ensureBase(StitchRenderStyle style, double ppm) {
    final ratio = _basePpm == 0 ? 0 : ppm / _basePpm;
    if (_base != null && style == _baseStyle && ratio > 0.75 && ratio < 1.33) {
      return;
    }
    _base?.dispose();
    _base = _rasterize(area, ppm, (c) {
      renderer.paintRange(c,
          from: 0, to: length, style: style, pixelsPerMm: ppm);
    });
    _baseStyle = style;
    _basePpm = ppm;
    // Older playback/detail bitmaps were drawn for the old style/scale.
    _clearProgress();
    _clearDetail();
  }

  /// Makes the progress bitmap cover exactly the finished chunks before
  /// [limit]. Moving forward only draws the new chunks on top of the old
  /// bitmap; scrubbing backwards rebuilds from the start once.
  void ensureProgress(StitchRenderStyle style, int limit) {
    final end = (limit ~/ chunkSize) * chunkSize;
    if (style != _progressStyle) _clearProgress();
    if (end == _progressEnd) return;
    if (end == 0) {
      _clearProgress();
      return;
    }
    final previous = end > _progressEnd ? _progress : null;
    final from = previous == null ? 0 : _progressEnd;
    final rect = _imageRect(area, _basePpm);
    final next = _rasterize(area, _basePpm, (c) {
      if (previous != null) {
        c.drawImageRect(
          previous,
          Rect.fromLTWH(
              0, 0, previous.width.toDouble(), previous.height.toDouble()),
          rect,
          Paint(),
        );
      }
      renderer.paintRange(c,
          from: from, to: end, style: style, pixelsPerMm: _basePpm);
    });
    _progress?.dispose();
    _progress = next;
    _progressStyle = style;
    _progressEnd = end;
  }

  /// Renders [visibleMm] at [ppm] when the base is too soft for it.
  /// Returns true when the detail bitmap changed (the view must repaint).
  bool updateDetail(
    StitchRenderStyle style,
    Rect visibleMm,
    double ppm,
    int limit,
  ) {
    if (ppm <= _basePpm * 1.15) {
      final had = _detail != null;
      _clearDetail();
      return had;
    }
    // Pad so small pans after this still land on sharp pixels.
    final pad = visibleMm.shortestSide * 0.1;
    final rect = visibleMm.inflate(pad).intersect(area);
    if (rect.isEmpty) return false;
    final p = min(ppm, maxTextureSide / max(rect.width, rect.height));
    if (_detail != null &&
        style == _detailStyle &&
        limit == _detailLimit &&
        _detailRect.contains(visibleMm.topLeft) &&
        _detailRect.contains(visibleMm.bottomRight) &&
        (p / _detailPpm - 1).abs() < 0.1) {
      return false;
    }
    _detail?.dispose();
    _detail = _rasterize(rect, p, (c) {
      c.clipRect(rect);
      renderer.paintRange(c, from: 0, to: limit, style: style, pixelsPerMm: p);
    });
    _detailStyle = style;
    _detailRect = _imageRect(rect, p);
    _detailPpm = p;
    _detailLimit = limit;
    return true;
  }

  /// Drops the detail bitmap (e.g. while playing, when it goes stale).
  void clearDetail() => _clearDetail();

  /// Paints stitches `[0, limit)` onto [canvas] in millimetre space.
  void paint(Canvas canvas, StitchRenderStyle style, int limit) {
    final complete = limit >= length;
    final image = complete ? _base : _progress;
    final paint = Paint()..filterQuality = FilterQuality.medium;
    final detail =
        _detail != null && _detailStyle == style && _detailLimit == limit
            ? _detail
            : null;

    canvas.save();
    if (detail != null) {
      canvas.clipRect(_detailRect, clipOp: ui.ClipOp.difference);
    }
    if (image != null) {
      _drawImage(canvas, image, _imageRect(area, _basePpm), paint);
    }
    if (!complete) {
      renderer.paintRange(canvas,
          from: _progressEnd, to: limit, style: style, pixelsPerMm: _basePpm);
    }
    canvas.restore();

    if (detail != null) _drawImage(canvas, detail, _detailRect, paint);
  }

  void dispose() {
    _base?.dispose();
    _base = null;
    _clearProgress();
    _clearDetail();
  }

  void _clearProgress() {
    _progress?.dispose();
    _progress = null;
    _progressEnd = 0;
    _progressStyle = null;
  }

  void _clearDetail() {
    _detail?.dispose();
    _detail = null;
    _detailLimit = -1;
  }

  /// Exact millimetre rect a bitmap of [areaMm] at [ppm] covers (pixel
  /// sizes are rounded up, so it is slightly larger than [areaMm]).
  static Rect _imageRect(Rect areaMm, double ppm) {
    final w = max(1, (areaMm.width * ppm).ceil());
    final h = max(1, (areaMm.height * ppm).ceil());
    return Rect.fromLTWH(areaMm.left, areaMm.top, w / ppm, h / ppm);
  }

  static void _drawImage(Canvas c, ui.Image image, Rect dst, Paint paint) {
    c.drawImageRect(
      image,
      Rect.fromLTWH(0, 0, image.width.toDouble(), image.height.toDouble()),
      dst,
      paint,
    );
  }

  static ui.Image _rasterize(
      Rect areaMm, double ppm, void Function(Canvas canvas) draw) {
    final w = max(1, (areaMm.width * ppm).ceil());
    final h = max(1, (areaMm.height * ppm).ceil());
    final recorder = ui.PictureRecorder();
    final canvas = Canvas(recorder)
      ..scale(ppm)
      ..translate(-areaMm.left, -areaMm.top);
    draw(canvas);
    final picture = recorder.endRecording();
    final image = picture.toImageSync(w, h);
    picture.dispose();
    return image;
  }
}

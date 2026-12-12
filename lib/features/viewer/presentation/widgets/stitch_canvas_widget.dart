import 'dart:async';
import 'dart:math';

import 'package:flutter/material.dart';
import 'package:maa_design_stitch_viewer/app/core/core.dart';
import 'package:maa_design_stitch_viewer/app/models/models.dart';
import 'package:maa_design_stitch_viewer/features/viewer/presentation/rendering/stitch_raster_cache.dart';
import 'package:maa_design_stitch_viewer/features/viewer/presentation/rendering/stitch_renderer.dart';

/// Pan/zoom view of decoded stitches.
///
/// The design is fitted to the viewport and kept as bitmaps by
/// [StitchRasterCache]: gestures only move a GPU texture, and once the user
/// stops at a close zoom the visible area is re-drawn sharp (up to
/// [maxZoom]× the fitted size).
class StitchCanvasWidget extends StatefulWidget {
  const StitchCanvasWidget({
    super.key,
    required this.design,
    required this.style,
    required this.showGrid,
    required this.currentStitchStep,
    required this.isPlaying,
    required this.transformationController,
  });

  final EmbroideryDesign design;
  final StitchRenderStyle style;
  final bool showGrid;
  final int currentStitchStep;
  final bool isPlaying;
  final TransformationController transformationController;

  static const double maxZoom = 80;
  static const double fitPadding = 24;

  /// Zooms by [factor] keeping [focalPoint] (viewport coords) fixed.
  static void zoomAround(
    TransformationController controller,
    double factor,
    Offset focalPoint,
  ) {
    final current = controller.value.getMaxScaleOnAxis();
    final target = (current * factor).clamp(1.0, maxZoom);
    final f = target / current;
    controller.value = Matrix4.identity()
      ..translateByDouble(focalPoint.dx, focalPoint.dy, 0, 1)
      ..scaleByDouble(f, f, 1, 1)
      ..translateByDouble(-focalPoint.dx, -focalPoint.dy, 0, 1)
      ..multiply(controller.value);
  }

  @override
  State<StitchCanvasWidget> createState() => _StitchCanvasWidgetState();
}

class _StitchCanvasWidgetState extends State<StitchCanvasWidget> {
  late StitchRasterCache _cache = _newCache();
  Offset _doubleTapPosition = Offset.zero;
  Size _size = Size.zero;
  double _dpr = 1;
  Timer? _detailTimer;

  /// Bumped when a bitmap changes outside of a widget update.
  int _version = 0;

  StitchRasterCache _newCache() =>
      StitchRasterCache(StitchRenderer(widget.design));

  @override
  void initState() {
    super.initState();
    widget.transformationController.addListener(_scheduleDetail);
  }

  @override
  void didUpdateWidget(covariant StitchCanvasWidget oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.transformationController != widget.transformationController) {
      oldWidget.transformationController.removeListener(_scheduleDetail);
      widget.transformationController.addListener(_scheduleDetail);
    }
    // Colour edits produce a new design object with the same stitches.
    if (!identical(oldWidget.design.stitches, widget.design.stitches)) {
      _cache.dispose();
      _cache = _newCache();
    }
    if (widget.isPlaying) {
      _detailTimer?.cancel();
      _cache.clearDetail();
    } else if (oldWidget.style != widget.style ||
        oldWidget.currentStitchStep != widget.currentStitchStep ||
        oldWidget.isPlaying) {
      _scheduleDetail();
    }
  }

  @override
  void dispose() {
    _detailTimer?.cancel();
    widget.transformationController.removeListener(_scheduleDetail);
    _cache.dispose();
    super.dispose();
  }

  /// Logical px per mm when the design is fitted to [size].
  double _fitFor(Size size) {
    final b = widget.design.bounds;
    return max(
      1e-3,
      min(
        (size.width - StitchCanvasWidget.fitPadding * 2) / max(b.width, 1),
        (size.height - StitchCanvasWidget.fitPadding * 2) / max(b.height, 1),
      ),
    );
  }

  Offset _originFor(Size size, double fit) {
    final b = widget.design.bounds;
    return Offset(
      (size.width - b.width * fit) / 2 - b.left * fit,
      (size.height - b.height * fit) / 2 - b.top * fit,
    );
  }

  /// Wait for gestures to settle before rendering the sharp close-up.
  void _scheduleDetail() {
    if (widget.isPlaying) return;
    _detailTimer?.cancel();
    _detailTimer = Timer(const Duration(milliseconds: 200), _updateDetail);
  }

  void _updateDetail() {
    if (!mounted || _size.isEmpty || widget.isPlaying) return;
    final fit = _fitFor(_size);
    final origin = _originFor(_size, fit);
    final matrix = widget.transformationController.value;
    final zoom = matrix.getMaxScaleOnAxis();
    final inverse = Matrix4.inverted(matrix);
    // Viewport corners → canvas coords → millimetres.
    final topLeft = MatrixUtils.transformPoint(inverse, Offset.zero);
    final bottomRight =
        MatrixUtils.transformPoint(inverse, _size.bottomRight(Offset.zero));
    final visibleMm = Rect.fromPoints(
      (topLeft - origin) / fit,
      (bottomRight - origin) / fit,
    );
    final changed = _cache.updateDetail(
      widget.style,
      visibleMm,
      fit * zoom * _dpr,
      min(widget.currentStitchStep, widget.design.stitches.length),
    );
    if (changed) setState(() => _version++);
  }

  void _onDoubleTap() {
    final c = widget.transformationController;
    if (c.value.getMaxScaleOnAxis() > 1.05) {
      c.value = Matrix4.identity();
    } else {
      StitchCanvasWidget.zoomAround(c, 4, _doubleTapPosition);
    }
  }

  @override
  Widget build(BuildContext context) {
    _dpr = MediaQuery.devicePixelRatioOf(context);
    return ColoredBox(
      color: AppColors.white,
      child: LayoutBuilder(
        builder: (context, constraints) {
          final size = constraints.biggest;
          if (size != _size) {
            _size = size;
            _scheduleDetail();
          }
          final fit = _fitFor(size);
          final limit =
              min(widget.currentStitchStep, widget.design.stitches.length);
          _cache.ensureBase(widget.style, _cache.baseResolutionFor(fit, _dpr));
          if (limit < widget.design.stitches.length) {
            _cache.ensureProgress(widget.style, limit);
          }
          return GestureDetector(
            onDoubleTapDown: (d) => _doubleTapPosition = d.localPosition,
            onDoubleTap: _onDoubleTap,
            child: InteractiveViewer(
              transformationController: widget.transformationController,
              minScale: 1,
              maxScale: StitchCanvasWidget.maxZoom,
              boundaryMargin: EdgeInsets.all(size.shortestSide * 0.5),
              child: SizedBox.fromSize(
                size: size,
                child: RepaintBoundary(
                  child: CustomPaint(
                    isComplex: true,
                    painter: _StitchPainter(
                      cache: _cache,
                      style: widget.style,
                      showGrid: widget.showGrid,
                      limit: limit,
                      fit: fit,
                      origin: _originFor(size, fit),
                      zoom: widget.transformationController,
                      version: _version,
                    ),
                  ),
                ),
              ),
            ),
          );
        },
      ),
    );
  }
}

class _StitchPainter extends CustomPainter {
  _StitchPainter({
    required this.cache,
    required this.style,
    required this.showGrid,
    required this.limit,
    required this.fit,
    required this.origin,
    required this.zoom,
    required this.version,
  });

  final StitchRasterCache cache;
  final StitchRenderStyle style;
  final bool showGrid;
  final int limit;
  final double fit;
  final Offset origin;
  final TransformationController zoom;
  final int version;

  @override
  void paint(Canvas canvas, Size size) {
    final b = cache.renderer.design.bounds;
    if (b.width <= 0 && b.height <= 0) return;

    canvas.save();
    canvas.translate(origin.dx, origin.dy);
    canvas.scale(fit);

    if (showGrid) _drawGrid(canvas, b);
    cache.paint(canvas, style, limit);

    final stitches = cache.renderer.design.stitches;
    if (limit > 0 && limit < stitches.length) {
      // Read (not listen to) the zoom so the crosshair keeps a steady size.
      final pxPerMm = fit * zoom.value.getMaxScaleOnAxis();
      _drawNeedle(canvas, stitches[limit - 1], pxPerMm);
    }
    canvas.restore();
  }

  /// 10 mm grid with a stronger line every 50 mm. Hairlines (width 0) stay
  /// one pixel wide at every zoom without repainting.
  void _drawGrid(Canvas canvas, Rect b) {
    final area = b.inflate(20);
    final minor = Paint()
      ..color = AppColors.border
      ..strokeWidth = 0;
    final major = Paint()
      ..color = AppColors.secondary.withValues(alpha: 0.35)
      ..strokeWidth = 0;
    for (var x = (area.left / 10).floorToDouble() * 10;
        x <= area.right;
        x += 10) {
      canvas.drawLine(Offset(x, area.top), Offset(x, area.bottom),
          x.round() % 50 == 0 ? major : minor);
    }
    for (var y = (area.top / 10).floorToDouble() * 10;
        y <= area.bottom;
        y += 10) {
      canvas.drawLine(Offset(area.left, y), Offset(area.right, y),
          y.round() % 50 == 0 ? major : minor);
    }
  }

  /// Crosshair at the current needle position during playback.
  void _drawNeedle(Canvas canvas, StitchPoint p, double pxPerMm) {
    final r = 9 / pxPerMm;
    final paint = Paint()
      ..color = AppColors.red
      ..style = PaintingStyle.stroke
      ..strokeWidth = 2 / pxPerMm;
    final c = Offset(p.x, p.y);
    canvas.drawCircle(c, r, paint);
    canvas.drawLine(c - Offset(r * 1.6, 0), c + Offset(r * 1.6, 0), paint);
    canvas.drawLine(c - Offset(0, r * 1.6), c + Offset(0, r * 1.6), paint);
  }

  @override
  bool shouldRepaint(covariant _StitchPainter old) =>
      old.cache != cache ||
      old.style != style ||
      old.showGrid != showGrid ||
      old.limit != limit ||
      old.fit != fit ||
      old.origin != origin ||
      old.version != version;
}

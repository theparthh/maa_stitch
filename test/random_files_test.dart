import 'dart:io';
import 'dart:math';
import 'dart:typed_data';

import 'package:flutter_test/flutter_test.dart';
import 'package:maa_design_stitch_viewer/app/models/models.dart';
import 'package:maa_design_stitch_viewer/app/services/stitch_parser_service.dart';

/// Any DST/DHP/EMB a user opens — not just the samples — must either show
/// or fail with a readable message. Never crash, hang or draw garbage.

EmbroideryDesign _decode(Uint8List bytes, String name) =>
    StitchParserService.decodeBytes(bytes, fileName: name, filePath: name);

/// Decodes [bytes] and checks the outcome is one of the two allowed ones.
void _expectHandled(Uint8List bytes, String name) {
  final watch = Stopwatch()..start();
  try {
    final d = _decode(bytes, name);
    if (d.renderMode == DesignRenderMode.stitches) {
      final b = d.bounds;
      expect([b.left, b.top, b.right, b.bottom].every((v) => v.isFinite),
          isTrue,
          reason: '$name: bounds must be finite');
      for (final p in d.stitches) {
        if (!p.x.isFinite || !p.y.isFinite) {
          fail('$name: non-finite stitch $p');
        }
      }
    }
  } on EmbroideryDecodeException catch (e) {
    expect(e.message.trim(), isNotEmpty, reason: name);
  }
  expect(watch.elapsed, lessThan(const Duration(seconds: 5)),
      reason: '$name decoded too slowly');
}

// ── Minimal Tajima DST writer (spec encoding) ───────────────────────────

List<int> _dstRecord(int dx, int dy, {bool jump = false, bool stop = false}) {
  var b0 = 0, b1 = 0, b2 = 0x03;
  if (jump) b2 |= 0x80;
  if (stop) b2 |= 0xC0;
  var x = dx, y = dy;
  if (x > 40) { b2 |= 0x04; x -= 81; }
  if (x < -40) { b2 |= 0x08; x += 81; }
  if (x > 13) { b1 |= 0x04; x -= 27; }
  if (x < -13) { b1 |= 0x08; x += 27; }
  if (x > 4) { b0 |= 0x04; x -= 9; }
  if (x < -4) { b0 |= 0x08; x += 9; }
  if (x > 1) { b1 |= 0x01; x -= 3; }
  if (x < -1) { b1 |= 0x02; x += 3; }
  if (x > 0) { b0 |= 0x01; x -= 1; }
  if (x < 0) { b0 |= 0x02; x += 1; }
  if (y > 40) { b2 |= 0x20; y -= 81; }
  if (y < -40) { b2 |= 0x10; y += 81; }
  if (y > 13) { b1 |= 0x20; y -= 27; }
  if (y < -13) { b1 |= 0x10; y += 27; }
  if (y > 4) { b0 |= 0x20; y -= 9; }
  if (y < -4) { b0 |= 0x10; y += 9; }
  if (y > 1) { b1 |= 0x80; y -= 3; }
  if (y < -1) { b1 |= 0x40; y += 3; }
  if (y > 0) { b0 |= 0x80; y -= 1; }
  if (y < 0) { b0 |= 0x40; y += 1; }
  assert(x == 0 && y == 0, 'move out of range');
  return [b0, b1, b2];
}

/// [squares] filled outlines of 20 mm, one colour each, 30 mm apart.
Uint8List _syntheticDst({int squares = 2, String label = 'SYNTH'}) {
  final body = <int>[];
  var stitches = 0;
  for (var s = 0; s < squares; s++) {
    if (s > 0) {
      body.addAll(_dstRecord(0, 0, stop: true));
      for (var i = 0; i < 3; i++) {
        body.addAll(_dstRecord(100, 0, jump: true)); // 30 mm jump
      }
    }
    for (final (dx, dy) in const [(1, 0), (0, 1), (-1, 0), (0, -1)]) {
      for (var i = 0; i < 8; i++) {
        body.addAll(_dstRecord(dx * 25, dy * 25)); // 8 × 2.5 mm = 20 mm
        stitches++;
      }
    }
  }
  body.addAll(const [0, 0, 0xF3]);
  final header = StringBuffer()
    ..write('LA:${label.padRight(16)}\r')
    ..write('ST:${stitches.toString().padLeft(7)}\r')
    ..write('CO:${(squares - 1).toString().padLeft(3)}\r');
  final h = List<int>.filled(512, 0x20);
  final text = header.toString().codeUnits;
  h.setRange(0, text.length, text);
  h[text.length] = 0x1A;
  return Uint8List.fromList([...h, ...body]);
}

void main() {
  group('synthetic files written by "another machine"', () {
    test('DST from the spec decodes with the right size and colours', () {
      final d = _decode(_syntheticDst(), 'machine_export.dst');
      expect(d.renderMode, DesignRenderMode.stitches);
      expect(d.totalStitches, 64);
      expect(d.threads, hasLength(2));
      expect(d.widthMm, closeTo(50, 0.01)); // 20 + 30 jump
      expect(d.heightMm, closeTo(20, 0.01));
    });

    test('DST with a blank label and odd extension case still opens', () {
      final d = _decode(_syntheticDst(squares: 1, label: ''), 'DESIGN.Dst');
      expect(d.totalStitches, 32);
    });

    test('DST without an END record is read to the last full record', () {
      final bytes = _syntheticDst(squares: 1);
      final d = _decode(Uint8List.sublistView(bytes, 0, bytes.length - 4),
          'no_end.dst');
      expect(d.totalStitches, greaterThan(28));
    });
  });

  group('broken or unexpected input never crashes', () {
    final samples = [
      'DST/14501.DST',
      'DST/14505.DST',
      'DHP/11006.DHP',
      'DHP/11011.DHP',
      'EMB/670.EMB',
      'EMB/721.EMB',
      'EMB/726.EMB',
    ].where((p) => File(p).existsSync()).toList();

    test('truncated at many lengths', () {
      for (final path in samples) {
        final bytes = File(path).readAsBytesSync();
        final name = path.split('/').last;
        for (final cut in {
          1, 3, 100, 511, 512, 513, 600, 2048, 4096,
          bytes.length ~/ 3, bytes.length ~/ 2, bytes.length - 1,
        }) {
          if (cut <= 0 || cut >= bytes.length) continue;
          _expectHandled(Uint8List.sublistView(bytes, 0, cut), name);
        }
      }
    });

    test('random byte corruption', () {
      final rng = Random(42);
      for (final path in samples) {
        final original = File(path).readAsBytesSync();
        final name = path.split('/').last;
        for (var round = 0; round < 6; round++) {
          final bytes = Uint8List.fromList(original);
          for (var i = 0; i < 40; i++) {
            bytes[rng.nextInt(bytes.length)] = rng.nextInt(256);
          }
          _expectHandled(bytes, name);
        }
      }
    });

    test('random bytes and junk with every extension', () {
      final rng = Random(7);
      for (final ext in const ['dst', 'DST', 'dhp', 'emb', 'EMB', 'txt']) {
        for (final size in const [1, 10, 512, 513, 515, 5000, 100000]) {
          final bytes =
              Uint8List.fromList(List.generate(size, (_) => rng.nextInt(256)));
          _expectHandled(bytes, 'random.$ext');
        }
        _expectHandled(Uint8List(2048), 'zeros.$ext');
        _expectHandled(
            Uint8List.fromList(List.filled(2048, 0xFF)), 'ones.$ext');
      }
    });

    test('an empty file gives a clear message', () {
      expect(
        () => _decode(Uint8List(0), 'empty.dst'),
        throwsA(isA<EmbroideryDecodeException>()),
      );
    });

    test('a JPEG renamed to .dst is rejected or handled', () {
      for (final path in ['DST/DST_1.jpeg', 'EMB/EMB_1.jpeg']) {
        if (!File(path).existsSync()) continue;
        _expectHandled(File(path).readAsBytesSync(), 'photo.dst');
        _expectHandled(File(path).readAsBytesSync(), 'photo.emb');
      }
    });

    test('a sample under another extension still opens by content', () {
      for (final path in samples) {
        final bytes = File(path).readAsBytesSync();
        for (final ext in const ['dst', 'dhp', 'emb']) {
          final d = _decode(bytes, 'renamed.$ext');
          expect(d.renderMode, isNotNull);
        }
      }
    });
  });
}

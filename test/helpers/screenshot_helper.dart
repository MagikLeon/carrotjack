import 'dart:io';
import 'dart:ui' as ui;

import 'package:flutter/rendering.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:carrotjack/ui/theme/endfield_theme.dart';

bool _previewFontsLoaded = false;

File? _findMaterialIconsFont() {
  final sep = Platform.pathSeparator;
  final relFromRoot = [
    'bin',
    'cache',
    'artifacts',
    'material_fonts',
    'MaterialIcons-Regular.otf',
  ].join(sep);

  final flutterRoot = Platform.environment['FLUTTER_ROOT'];
  if (flutterRoot != null && flutterRoot.isNotEmpty) {
    final file = File('$flutterRoot$sep$relFromRoot');
    if (file.existsSync()) return file;
  }

  var dir = File(Platform.resolvedExecutable).parent;
  for (var i = 0; i < 8; i++) {
    for (final rel in [
      ['material_fonts', 'MaterialIcons-Regular.otf'].join(sep),
      ['artifacts', 'material_fonts', 'MaterialIcons-Regular.otf'].join(sep),
      relFromRoot,
    ]) {
      final candidate = File('${dir.path}$sep$rel');
      if (candidate.existsSync()) return candidate;
    }
    final parent = dir.parent;
    if (parent.path == dir.path) break;
    dir = parent;
  }
  return null;
}

/// Loads local Latin/CJK fonts and Flutter SDK MaterialIcons once per test
/// process so exported PNG screenshots render crisp Chinese text, suit glyphs,
/// and Material icons instead of fallback test boxes.
Future<void> loadPreviewFonts() async {
  if (_previewFontsLoaded) return;
  _previewFontsLoaded = true;

  const latinFontSets = [
    [r'C:\Windows\Fonts\arial.ttf', r'C:\Windows\Fonts\arialbd.ttf'],
    [r'C:\Windows\Fonts\seguisym.ttf'],
  ];
  for (final paths in latinFontSets) {
    final existing = paths.map(File.new).where((f) => f.existsSync()).toList();
    if (existing.isNotEmpty) {
      final loader = FontLoader('Roboto');
      for (final file in existing) {
        final bytes = await file.readAsBytes();
        loader.addFont(Future<ByteData>.value(ByteData.sublistView(bytes)));
      }
      await loader.load();
      break;
    }
  }

  const cjkFontSets = [
    [r'C:\Windows\Fonts\Deng.ttf', r'C:\Windows\Fonts\Dengb.ttf'],
    [r'C:\Windows\Fonts\simhei.ttf'],
    [r'C:\Windows\Fonts\msyh.ttc', r'C:\Windows\Fonts\msyhbd.ttc'],
  ];
  for (final paths in cjkFontSets) {
    final existing = paths.map(File.new).where((f) => f.existsSync()).toList();
    if (existing.isNotEmpty) {
      final loader = FontLoader('Microsoft YaHei');
      for (final file in existing) {
        final bytes = await file.readAsBytes();
        loader.addFont(Future<ByteData>.value(ByteData.sublistView(bytes)));
      }
      await loader.load();
      break;
    }
  }

  final iconFontFile = _findMaterialIconsFont();
  if (iconFontFile != null) {
    final bytes = await iconFontFile.readAsBytes();
    final loader = FontLoader('MaterialIcons');
    loader.addFont(Future<ByteData>.value(ByteData.sublistView(bytes)));
    await loader.load();
  }
}

/// Captures the [RepaintBoundary] referenced by [boundaryKey] into
/// `test_screenshots/<outputFileName>`.
Future<void> captureBoundaryPng(
  WidgetTester tester, {
  required GlobalKey boundaryKey,
  required String outputFileName,
  double pixelRatio = 2.0,
}) async {
  await tester.runAsync(() async {
    final boundary =
        boundaryKey.currentContext!.findRenderObject()!
            as RenderRepaintBoundary;
    final image = await boundary.toImage(pixelRatio: pixelRatio);
    final byteData = await image.toByteData(format: ui.ImageByteFormat.png);
    final dir = Directory('test_screenshots');
    if (!dir.existsSync()) {
      dir.createSync(recursive: true);
    }
    final file = File('${dir.path}${Platform.pathSeparator}$outputFileName');
    await file.writeAsBytes(byteData!.buffer.asUint8List());
  });
}

/// Pumps [widget] inside a themed [MaterialApp] at [size], verifies zero
/// framework exceptions, and exports a PNG to `test_screenshots/<fileName>`.
Future<void> captureScreenPng(
  WidgetTester tester, {
  required Size size,
  required Widget widget,
  required String fileName,
  Duration pumpDuration = const Duration(milliseconds: 200),
}) async {
  await tester.runAsync(loadPreviewFonts);
  final boundaryKey = GlobalKey();
  tester.view.physicalSize = size;
  tester.view.devicePixelRatio = 1.0;
  addTearDown(() {
    tester.view.resetPhysicalSize();
    tester.view.resetDevicePixelRatio();
  });

  await tester.pumpWidget(
    RepaintBoundary(
      key: boundaryKey,
      child: MaterialApp(
        debugShowCheckedModeBanner: false,
        theme: buildEndfieldTheme(),
        home: widget,
      ),
    ),
  );
  await tester.pump(pumpDuration);
  expect(tester.takeException(), isNull);

  await captureBoundaryPng(
    tester,
    boundaryKey: boundaryKey,
    outputFileName: fileName,
  );
}

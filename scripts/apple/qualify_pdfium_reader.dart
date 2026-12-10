// Paired reader qualification for an unshipped PDFium export-profile candidate.
// Run once per source-built library using the locked pdfrx_engine packages:
//   dart --packages=<package_config.json> qualify_pdfium_reader.dart \
//     <absolute-library-path> <pinned-pdfium-source>/testing/resources <result.json>
// Compare the complete JSON outputs. This harness changes no application input,
// requests no network data, and uses fixtures already in the pinned PDFium source.
// Its runtime libraries and source-build provenance are recorded in
// docs/maintainers/pdfium-export-investigation-2026-12-09.json.

import 'dart:convert';
import 'dart:io';
import 'dart:typed_data';

import 'package:crypto/crypto.dart';
// ignore: depend_on_referenced_packages, this qualification harness uses the locked subpackage package config.
import 'package:pdfrx_engine/pdfrx_engine.dart';

List<double> rect(PdfRect value) => [value.left, value.top, value.right, value.bottom];
Object? dest(PdfDest? value) => value == null ? null : [value.pageNumber, value.command.name, value.params];
Object outline(PdfOutlineNode value) => [value.title, dest(value.dest), value.children.map(outline).toList()];
Object link(PdfLink value) => [
  value.url?.toString(),
  dest(value.dest),
  value.rects.map(rect).toList(),
  value.annotation?.toString(),
];
String digest(Object value) => sha256.convert(utf8.encode(jsonEncode(value))).toString();
int renderCount = 0;
int pageCount = 0;

Future<Map<String, Object?>> pageResult(PdfPage page, {bool extended = true}) async {
  pageCount++;
  final raw = await page.loadText();
  final text = await page.loadStructuredText();
  final matches = await text
      .allMatches(RegExp(r'[A-Za-z]{2,}'))
      .map((m) => [m.start, m.end, m.text, rect(m.bounds)])
      .toList();
  final outputs = <Object>[];
  final modes = extended ? PdfAnnotationRenderingMode.values : [PdfAnnotationRenderingMode.annotationAndForms];
  for (final mode in modes) {
    final image = await page.render(
      width: 233,
      height: 197,
      fullWidth: 233,
      fullHeight: 197,
      annotationRenderingMode: mode,
    );
    if (image == null) throw StateError('render returned null');
    outputs.add([mode.name, image.width, image.height, sha256.convert(image.pixels).toString()]);
    image.dispose();
    renderCount++;
  }
  if (extended) {
    for (final flags in [PdfPageRenderFlags.printing, PdfPageRenderFlags.grayscale]) {
      final image = await page.render(
        width: 117,
        height: 83,
        fullWidth: 311,
        fullHeight: 251,
        x: 31,
        y: 19,
        rotationOverride: PdfPageRotation.clockwise90,
        flags: flags,
      );
      if (image == null) throw StateError('cropped render returned null');
      outputs.add([flags, image.width, image.height, sha256.convert(image.pixels).toString()]);
      image.dispose();
      renderCount++;
    }
  }
  return {
    'dimensions': [page.width, page.height, page.rotation.name],
    'raw': raw == null ? null : digest([raw.fullText, raw.charRects.map(rect).toList()]),
    'structured': digest([
      text.fullText,
      text.charRects.map(rect).toList(),
      text.fragments.map((f) => [f.index, f.length, rect(f.bounds), f.direction.name]).toList(),
    ]),
    'matches': digest(matches),
    'links': (await page.loadLinks()).map(link).toList(),
    'explicit_links': (await page.loadLinks(enableAutoLinkDetection: false)).map(link).toList(),
    'renders': outputs,
  };
}

Future<Map<String, Object?>> documentResult(PdfDocument doc, {bool extended = true}) async => {
  'count': doc.pages.length,
  'encrypted': doc.isEncrypted,
  'permissions': [doc.permissions?.permissions, doc.permissions?.securityHandlerRevision],
  'outline': (await doc.loadOutline()).map(outline).toList(),
  'pages': [for (final page in doc.pages.take(3)) await pageResult(page, extended: extended)],
};
Future<Object> caught(Future<void> Function() action) async {
  try {
    await action();
    return 'unexpected_success';
  } catch (e) {
    return [e.runtimeType.toString(), e.toString()];
  }
}

Future<void> main(List<String> args) async {
  Pdfrx.pdfiumModulePath = args[0];
  final resources = args[1];
  final results = <String, Object?>{};
  await pdfrxInitialize(tmpPath: '${Directory.systemTemp.path}/pleazyng-pdfium-qualification');
  final fixtures = [
    'hello_world.pdf',
    'hello_world_compressed_stream.pdf',
    'hello_world_2_pages.pdf',
    'hello_world_2_pages_shared_resources_dict.pdf',
    'text_font.pdf',
    'font_matrix.pdf',
    'vertical_text.pdf',
    'rotated_text_90.pdf',
    'cropped_text.pdf',
    'multiple_form_types.pdf',
    'text_form.pdf',
    'text_form_multiline.pdf',
    'combobox_form.pdf',
    'listbox_form.pdf',
    'bookmarks.pdf',
    'weblinks.pdf',
    'weblinks_across_lines.pdf',
    'links_highlights_annots.pdf',
    'jpx_lzw.pdf',
    'embedded_images.pdf',
    'rotated_image.pdf',
    'annotation_highlight_square_with_ap.pdf',
    'annotation_stamp_with_ap.pdf',
    'encrypted_hello_world_r2.pdf',
    'encrypted_hello_world_r3.pdf',
    'encrypted_hello_world_r5.pdf',
    'encrypted_hello_world_r6.pdf',
  ];
  for (final name in fixtures) {
    final doc = await PdfDocument.openFile('$resources/$name', passwordProvider: createSimplePasswordProvider('âge'));
    results[name] = await documentResult(doc);
    if (name == 'encrypted_hello_world_r6.pdf') {
      final bytes = await doc.encodePdf(removeSecurity: true);
      final reopened = await PdfDocument.openData(bytes, sourceName: 'security-removed');
      results['security_removed'] = await documentResult(reopened, extended: false);
      await reopened.dispose();
    }
    await doc.dispose();
  }
  final data = await File('$resources/hello_world_2_pages.pdf').readAsBytes();
  for (final threshold in [0, 1024 * 1024]) {
    final doc = await PdfDocument.openData(
      data,
      sourceName: 'memory-$threshold',
      maxSizeToCacheOnMemory: threshold,
      useProgressiveLoading: true,
    );
    results['memory_initial_$threshold'] = doc.pages.map((p) => p.isLoaded).toList();
    await doc.loadPagesProgressively(startPageNumber: 2);
    results['memory_$threshold'] = await documentResult(doc, extended: false);
    await doc.dispose();
  }
  final custom = await PdfDocument.openCustom(
    read: (buffer, position, size) {
      final end = (position + size).clamp(0, data.length);
      final count = end - position;
      buffer.setRange(0, count, data, position);
      return count;
    },
    fileSize: data.length,
    sourceName: 'custom',
    maxSizeToCacheOnMemory: 0,
  );
  results['custom'] = await documentResult(custom, extended: false);
  await custom.dispose();

  final source = await PdfDocument.openData(data, sourceName: 'assembly-source');
  final merged = await PdfDocument.createNew(sourceName: 'assembly-output');
  merged.pages = [source.pages[1].rotatedTo(PdfPageRotation.clockwise90), source.pages[0], source.pages[1]];
  results['assembled'] = await merged.assemble();
  final encoded = await merged.encodePdf();
  final reopened = await PdfDocument.openData(encoded, sourceName: 'assembly-reopened');
  results['assembly'] = await documentResult(reopened, extended: false);
  await reopened.dispose();
  merged.pages = [merged.pages.last, merged.pages.first];
  await merged.assemble();
  results['move_delete'] = await documentResult(merged, extended: false);
  final savedAgain = await merged.encodePdf(incremental: true);
  final reopenedAgain = await PdfDocument.openData(savedAgain, sourceName: 'incremental-reopened');
  results['incremental'] = await documentResult(reopenedAgain, extended: false);
  await reopenedAgain.dispose();
  await merged.dispose();
  await source.dispose();

  final jpeg = await PdfDocument.createFromJpegData(
    await File('$resources/mona_lisa.jpg').readAsBytes(),
    width: 144,
    height: 216,
    sourceName: 'jpeg-created',
  );
  results['jpeg'] = await documentResult(jpeg, extended: false);
  final jpegReopened = await PdfDocument.openData(await jpeg.encodePdf(), sourceName: 'jpeg-reopened');
  results['jpeg_reopened'] = await documentResult(jpegReopened, extended: false);
  await jpegReopened.dispose();
  await jpeg.dispose();
  results['bad_password'] = await caught(() async {
    final doc = await PdfDocument.openFile(
      '$resources/encrypted_hello_world_r6.pdf',
      passwordProvider: createSimplePasswordProvider('incorrect'),
    );
    await doc.dispose();
  });
  results['invalid_document'] = await caught(() async {
    final doc = await PdfDocument.openData(Uint8List.fromList([1, 2, 3, 4]), sourceName: 'invalid');
    await doc.dispose();
  });
  results['counts'] = {'fixtures': fixtures.length, 'pages': pageCount, 'renders': renderCount};
  await PdfrxEntryFunctions.instance.stopBackgroundWorker();
  final output = File(args[2]);
  await output.writeAsString('${jsonEncode(results)}\n');
  stdout.writeln(jsonEncode({'output': output.path, 'sha256': digest(results), 'counts': results['counts']}));
}

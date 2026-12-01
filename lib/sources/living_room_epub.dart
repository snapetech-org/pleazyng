import 'dart:convert';

import 'package:path/path.dart' as p;
import 'package:xml/xml.dart';

import 'source_models.dart';
import 'source_transport.dart';

typedef LivingRoomEpubPage = ({String href, String text});
typedef LivingRoomEpub = ({bool rtl, List<LivingRoomEpubPage> pages});

/// Reads bounded XHTML from the EPUB spine in order. Only visible text and
/// image descriptions reach the TV view.
Future<LivingRoomEpub> livingRoomEpub(Map<String, int> files, Future<String> Function(String name) read) async {
  Future<XmlDocument?> xml(String? path, int limit) async {
    if (path == null || !files.containsKey(path)) return null;
    if (files[path]! > limit) throw const SourceDocumentLimit();
    final markup = (await read(path)).replaceFirst(RegExp(r'<!DOCTYPE\s+html\s*>', caseSensitive: false), '');
    if (RegExp(r'<!\s*(?:DOCTYPE|ENTITY)', caseSensitive: false).hasMatch(markup)) return null;
    try {
      return XmlDocument.parse(markup);
    } on XmlException {
      return null;
    }
  }

  final container = await xml('META-INF/container.xml', 32 * 1024);
  final root = container?.descendantElements.where((node) => node.name.local == 'rootfile').firstOrNull;
  final packagePath = root?.getAttribute('full-path');
  final package = await xml(packagePath, 512 * 1024);
  final spine = package?.descendantElements.where((node) => node.name.local == 'spine').firstOrNull;
  if (packagePath == null || package == null || spine == null) {
    throw const SourceException(SourceFailure.invalidData);
  }
  final manifest = {
    for (final item in package.descendantElements.where((node) => node.name.local == 'item'))
      if (item.getAttribute('id') case final id?)
        if (item.getAttribute('media-type') == 'application/xhtml+xml') id: item.getAttribute('href'),
  };
  final paths = <String>{};
  for (final item in spine.childElements.where((node) => node.name.local == 'itemref')) {
    if (item.getAttribute('linear') == 'no') continue;
    final href = manifest[item.getAttribute('idref')];
    final uri = href == null ? null : Uri.tryParse(href);
    if (uri == null || uri.hasScheme || uri.hasAuthority || uri.hasQuery || uri.path.startsWith('/')) continue;
    final path = p.posix.normalize(p.posix.join(p.posix.dirname(packagePath), uri.pathSegments.join('/')));
    if (!path.startsWith('../') && files.containsKey(path)) paths.add(path);
  }

  var available = 12 * 1024 * 1024;
  final pages = <LivingRoomEpubPage>[];
  for (final path in paths) {
    final chapter = await xml(path, 1024 * 1024);
    final body = chapter?.descendantElements.where((node) => node.name.local == 'body').firstOrNull;
    if (body == null) continue;
    final buffer = StringBuffer();
    _appendText(body, buffer);
    final pending = StringBuffer();
    void save() {
      if (pending.isEmpty) return;
      final text = pending.toString();
      available -= text.length;
      if (available < 0 || pages.length >= 12000) throw const SourceDocumentLimit();
      pages.add((href: path, text: text));
      pending.clear();
    }

    for (final value in const LineSplitter().convert(buffer.toString())) {
      final line = value.trim();
      if (line.isEmpty) continue;
      final runes = line.runes.toList(growable: false);
      for (var start = 0; start < runes.length;) {
        var end = start + 460;
        if (end < runes.length) {
          final space = runes.lastIndexOf(32, end);
          if (space > start + 350) end = space;
        } else {
          end = runes.length;
        }
        if (pending.isNotEmpty && pending.length + (end - start) * 2 > 1050) save();
        if (pending.isNotEmpty) pending.write('\n\n');
        pending.write(String.fromCharCodes(runes.getRange(start, end)).trim());
        start = end;
      }
    }
    save();
  }
  if (pages.isEmpty) throw const SourceException(SourceFailure.unsupported);
  return (rtl: spine.getAttribute('page-progression-direction') == 'rtl', pages: pages);
}

void _appendText(XmlNode node, StringBuffer buffer, [int depth = 0]) {
  if (depth > 120) return;
  if (node is XmlText) {
    buffer.write(node.value.replaceAll(RegExp(r'\s+'), ' '));
    return;
  }
  if (node is! XmlElement) return;
  final name = node.name.local.toLowerCase();
  if (const {'script', 'style', 'iframe', 'svg', 'nav', 'rt', 'rp', 'noscript'}.contains(name)) return;
  if (name == 'img') {
    final alt = node.getAttribute('alt')?.trim();
    if (alt != null && alt.isNotEmpty) buffer.writeln(alt);
    return;
  }
  for (final child in node.children) {
    _appendText(child, buffer, depth + 1);
  }
  if (const {'div', 'p', 'li', 'br', 'blockquote', 'h1', 'h2', 'h3', 'h4', 'h5', 'h6'}.contains(name)) {
    buffer.writeln();
  }
}

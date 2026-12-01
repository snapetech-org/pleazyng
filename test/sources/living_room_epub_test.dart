import 'dart:convert';

import 'package:flutter_test/flutter_test.dart';
import 'package:plezy/sources/living_room_epub.dart';

void main() {
  test('TV EPUB follows its spine and reads only bundled visible text', () async {
    const documents = {
      'META-INF/container.xml': '<container><rootfiles><rootfile full-path="OPS/book.opf"/></rootfiles></container>',
      'OPS/book.opf': '''
        <package><manifest>
          <item id="end" href="end.xhtml" media-type="application/xhtml+xml"/>
          <item id="start" href="first%20chapter.xhtml" media-type="application/xhtml+xml"/>
          <item id="remote" href="https://example.invalid/bad.xhtml" media-type="application/xhtml+xml"/>
        </manifest><spine page-progression-direction="rtl">
          <itemref idref="start"/><itemref idref="remote"/><itemref idref="end"/>
        </spine></package>
      ''',
      'OPS/first chapter.xhtml': '''
        <!DOCTYPE html><html><body>
          <h1>First chapter</h1><script>hidden()</script>
          <img src="https://example.invalid/image" alt="A lighthouse"/>
        </body></html>
      ''',
      'OPS/end.xhtml': '<html><body><p>Last chapter</p></body></html>',
    };
    final reads = <String>[];
    final book = await livingRoomEpub(
      {for (final entry in documents.entries) entry.key: utf8.encode(entry.value).length},
      (path) async {
        reads.add(path);
        return documents[path]!;
      },
    );
    expect(book.rtl, isTrue);
    expect(book.pages.map((page) => page.href), ['OPS/first chapter.xhtml', 'OPS/end.xhtml']);
    expect(book.pages.first.text, 'First chapter\n\nA lighthouse');
    expect(book.pages.last.text, 'Last chapter');
    expect(reads, ['META-INF/container.xml', 'OPS/book.opf', 'OPS/first chapter.xhtml', 'OPS/end.xhtml']);
  });
}

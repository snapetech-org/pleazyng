import 'package:plezy/widgets/visibility_aware_image.dart';
import 'dart:async';
import 'dart:io';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:material_symbols_icons/symbols.dart';
import 'package:path/path.dart' as p;
import 'package:path_provider/path_provider.dart';
import 'package:provider/provider.dart';
import 'package:uuid/uuid.dart';

import '../../i18n/strings.g.dart';
import '../../sources/comic_document.dart';
import '../../sources/content_access.dart';
import '../../sources/living_room_epub.dart';
import '../../sources/publication_archive.dart';
import '../../sources/source_controller.dart';
import '../../sources/source_models.dart';
import '../../utils/platform_detector.dart';
import '../../utils/serial_future_queue.dart';
import '../../utils/snackbar_helper.dart';
import '../../widgets/app_icon.dart';
import 'source_widgets.dart';

bool _pdfEdition(PublicationFile file) =>
    file.mimeType.split(';').first.trim().toLowerCase() == 'application/pdf' ||
    file.name.toLowerCase().endsWith('.pdf');

bool supportsLocalPublicationReader(PublicationFile file) {
  if (!PlatformDetector.canReadPublications || !file.isReadable) return false;
  return !PlatformDetector.usesLivingRoomPublications ||
      file.kind == SourceItemKind.comic ||
      file.mimeType.split(';').first.trim().toLowerCase() == 'application/epub+zip' ||
      file.name.toLowerCase().endsWith('.epub') ||
      (PlatformDetector.isAppleTV() && _pdfEdition(file));
}

class LivingRoomPublicationScreen extends StatefulWidget {
  const LivingRoomPublicationScreen({super.key, required this.entry, required this.file});

  final SourceEntry entry;
  final PublicationFile file;

  @override
  State<LivingRoomPublicationScreen> createState() => _LivingRoomPublicationScreenState();
}

class _LivingRoomPublicationScreenState extends State<LivingRoomPublicationScreen> {
  static const _pdfChannel = MethodChannel('app.pleazyng/publication_pdf');
  final _pageScroll = ScrollController();
  final _writes = SerialFutureQueue();
  SourceController? _sources;
  String? _profile;
  int? _epoch;
  Timer? _expiry;
  SourcePreviewSession? _loan;
  DownloadedFileLease? _offline;
  PublicationArchive? _archive;
  PublicationServer? _server;
  File? _pdfFile;
  PublicationProgress? _progress;
  List<({String href, String? text})> _pages = [];
  Future<Uint8List?>? _pageImage;
  bool _rendering = false;
  var _index = 0;
  var _rtl = false;
  var _loading = true;
  var _closed = false;
  Object? _error;

  bool get _valid =>
      mounted &&
      !_closed &&
      !widget.file.loanExpired &&
      _sources?.current(_epoch ?? -1) == true &&
      _sources?.blocked == false;

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (mounted) unawaited(_load());
    });
  }

  Future<void> _load() async {
    final sources = context.read<SourceController>();
    final file = widget.file;
    final entry = widget.entry;
    try {
      if (!supportsLocalPublicationReader(file)) throw const SourceException(SourceFailure.unsupported);
      await sources.ready;
      if (!mounted) return;
      sources.requireSession();
      _sources = sources;
      _profile = sources.profileId;
      _epoch = sources.generation;
      sources.addListener(_retireIfInvalid);
      if (file.loanExpired) throw const SourceException(SourceFailure.permission);
      if (file.loanUntil case final until?) {
        _expiry = Timer(Duration(milliseconds: until - DateTime.now().millisecondsSinceEpoch), _retireIfInvalid);
      }
      if (!file.sampleOnly) {
        final progress = await sources.openProgress(
          entry,
          PublicationProgress(
            entryKey: entry.key,
            edition: file.progressFingerprint,
            mode: PublicationMode.reading,
            session: const Uuid().v4(),
          ),
        );
        if (!_valid) return;
        if (sources.cloudConflict(progress.key) ||
            await sources.repository.remoteConflict(_profile!, progress.key) != null) {
          throw const SourceException(SourceFailure.conflict);
        }
        if (!_valid) return;
        sources.holdProgress(progress.key);
        _progress = progress;
      }

      final comic = file.kind == SourceItemKind.comic;
      final pdf = !comic && _pdfEdition(file);
      final temp = await getTemporaryDirectory();
      if (!_valid) return;
      PublicationArchive? archive;
      if (comic && file.streamOnly) {
        final pages = await sources.adapter(entry.sourceId).comicPages(file);
        if (pages == null) throw const SourceException(SourceFailure.unsupported);
        if (!_valid) return;
        archive = await PublicationArchive.stream(pages, temp);
      } else {
        late final File local;
        if (file.sampleOnly || file.loanUntil != null) {
          final loan = file.sampleOnly ? sources.beginPreview(entry, file) : sources.beginPeriodicalLoan(entry, file);
          _loan = loan;
          local = await loan.open();
        } else {
          final fetched = await sources.content(entry, file);
          if (!_valid) return;
          final lease = await sources.downloads.acquireLocal(_profile!, entry.sourceId, file);
          if (!_valid) {
            await lease?.release();
            return;
          }
          _offline = lease;
          local = lease?.file ?? fetched;
        }
        if (!_valid) return;
        if (pdf) {
          final count = await _pdfChannel.invokeMethod<int>('pageCount', {'path': local.path});
          if (!_valid) return;
          if (count == null || count < 1 || count > 10000) throw const SourceException(SourceFailure.invalidData);
          _pdfFile = local;
          _pages = List.generate(count, (i) => (href: 'page=${i + 1}', text: null));
        } else {
          archive = await PublicationArchive.open(local, temp, comic: comic);
        }
      }
      if (!_valid) {
        await archive?.close();
        return;
      }
      _archive = archive;
      if (comic && archive != null) {
        final document = archive.comicDocument;
        _pages = [
          for (final page in document?.pages ?? const <ComicPage>[])
            (href: page.name, text: page.textLayers.values.firstOrNull),
        ];
        _rtl = document?.direction == 'rtl';
        if (archive.pageSource != null) {
          final server = PublicationServer(archive, valid: () => _valid);
          _server = server;
          await server.start();
          if (!_valid) {
            await server.close();
            return;
          }
        }
      } else if (archive != null) {
        final directory = archive.directory.path;
        final book = await livingRoomEpub(archive.files, (name) => File(p.join(directory, name)).readAsString());
        if (!_valid) return;
        _pages = book.pages;
        _rtl = book.rtl;
      }
      if (_pages.isEmpty) throw const SourceException(SourceFailure.invalidData);
      final locator = _progress?.locator;
      final oldIndex = (locator?.page ?? 1) - 1;
      final href = locator?.href.split('#').first;
      final chapter = href == null ? -1 : _pages.indexWhere((page) => page.href == href);
      setState(() {
        _index = oldIndex >= 0 && oldIndex < _pages.length && (pdf || _pages[oldIndex].href == href)
            ? oldIndex
            : chapter >= 0
            ? chapter
            : oldIndex.clamp(0, _pages.length - 1);
        _requestPdf();
        _loading = false;
      });
    } on Object catch (error) {
      if (mounted && (_sources == null || _valid)) {
        setState(() {
          _error = error;
          _loading = false;
        });
      } else {
        _retireIfInvalid();
      }
      await _disposeContent().catchError((Object _) {});
    }
  }

  void _retireIfInvalid() {
    if (_valid) return;
    if (mounted) {
      setState(() {
        _error = SourceException(widget.file.loanExpired ? SourceFailure.permission : SourceFailure.cancelled);
        _loading = false;
      });
    }
    unawaited(_disposeContent().catchError((Object _) {}));
  }

  Future<void> _disposeContent() async {
    final server = _server;
    final archive = _archive;
    final lease = _offline;
    final loan = _loan;
    _archive = null;
    _server = null;
    _offline = null;
    _loan = null;
    _pdfFile = null;
    _pageImage = null;
    try {
      if (server != null) {
        await server.close();
      } else {
        await archive?.close();
      }
    } finally {
      try {
        await lease?.release();
      } finally {
        await loan?.dispose();
      }
    }
  }

  void _requestPdf() {
    final file = _pdfFile;
    if (file != null) {
      _rendering = true;
      _pageImage = _pdfChannel
          .invokeMethod<Uint8List>('renderPage', {'path': file.path, 'page': _index + 1})
          .then<Uint8List?>((data) => data, onError: (Object _) => null)
          .whenComplete(() => _rendering = false);
    }
  }

  void _scroll(double delta) {
    if (!_pageScroll.hasClients) return;
    final position = _pageScroll.position;
    _pageScroll.jumpTo((position.pixels + delta).clamp(position.minScrollExtent, position.maxScrollExtent));
  }

  void _go(int index) {
    if (!_valid || index < 0 || index >= _pages.length || index == _index || _rendering) return;
    setState(() {
      _index = index;
      _requestPdf();
    });
    if (_pageScroll.hasClients) _pageScroll.jumpTo(0);
    if (_progress == null) return;
    final page = _pages[index];
    final fraction = (index + 1) / _pages.length;
    unawaited(
      _writes.run(() async {
        final owner = _sources!;
        if (!owner.current(_epoch!) || owner.blocked) return;
        try {
          _progress = await owner.repository.saveProgress(
            _profile!,
            _progress!.copyWith(
              fraction: fraction,
              locator: ReadingLocator(
                href: page.href,
                page: index + 1,
                progression: fraction,
                text: String.fromCharCodes(page.text?.runes.take(120) ?? const <int>[]),
              ),
            ),
          );
          owner.scheduleSync();
        } on Object catch (error) {
          if (mounted && _valid) showErrorSnackBar(context, sourceFailureText(error));
        }
      }),
    );
  }

  @override
  void dispose() {
    _closed = true;
    _expiry?.cancel();
    _sources?.removeListener(_retireIfInvalid);
    final key = _progress?.key;
    if (key != null) unawaited(_writes.settled.whenComplete(() => _sources?.releaseProgress(key)));
    unawaited(_disposeContent().catchError((Object _) {}));
    _pageScroll.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final error = _error;
    return Scaffold(
      appBar: AppBar(title: Text(widget.entry.displayTitle)),
      body: error != null
          ? Center(child: SourceErrorMessage(message: sourceFailureText(error)))
          : _loading || !_valid
          ? const Center(child: CircularProgressIndicator())
          : SafeArea(
              child: CallbackShortcuts(
                bindings: {
                  const SingleActivator(LogicalKeyboardKey.pageDown): () => _go(_index + 1),
                  const SingleActivator(LogicalKeyboardKey.pageUp): () => _go(_index - 1),
                  const SingleActivator(LogicalKeyboardKey.arrowRight): () => _go(_index + (_rtl ? -1 : 1)),
                  const SingleActivator(LogicalKeyboardKey.arrowLeft): () => _go(_index + (_rtl ? 1 : -1)),
                  const SingleActivator(LogicalKeyboardKey.arrowDown): () => _scroll(180),
                  const SingleActivator(LogicalKeyboardKey.arrowUp): () => _scroll(-180),
                },
                child: Focus(
                  autofocus: true,
                  child: Column(
                    children: [
                      Expanded(child: _view()),
                      Row(
                        mainAxisAlignment: MainAxisAlignment.center,
                        children: [
                          IconButton(
                            tooltip: t.fileSources.previousPage,
                            icon: AppIcon(_rtl ? Symbols.chevron_right_rounded : Symbols.chevron_left_rounded),
                            onPressed: _index == 0 ? null : () => _go(_index - 1),
                          ),
                          Padding(
                            padding: const EdgeInsets.symmetric(horizontal: 24),
                            child: Semantics(liveRegion: true, child: Text('${_index + 1} / ${_pages.length}')),
                          ),
                          IconButton(
                            tooltip: t.fileSources.nextPage,
                            icon: AppIcon(_rtl ? Symbols.chevron_left_rounded : Symbols.chevron_right_rounded),
                            onPressed: _index + 1 >= _pages.length ? null : () => _go(_index + 1),
                          ),
                        ],
                      ),
                    ],
                  ),
                ),
              ),
            ),
    );
  }

  Widget _view() {
    final page = _pages[_index];
    if (_pageImage case final rendering?) {
      return FutureBuilder<Uint8List?>(
        key: ValueKey(_index),
        future: rendering,
        builder: (context, snapshot) {
          if (snapshot.connectionState != ConnectionState.done) {
            return const Center(child: CircularProgressIndicator());
          }
          final data = snapshot.data;
          return Center(
            child: data == null
                ? SourceErrorMessage(message: sourceFailureText(const SourceException(SourceFailure.invalidData)))
                : VisibilityAwareImage(builder: (context) => Image.memory(data, fit: BoxFit.contain)),
          );
        },
      );
    }
    final archive = _archive;
    if (archive?.comic == true) {
      final server = _server;
      return Center(
        child: server == null
            ? VisibilityAwareImage(
                builder: (context) => Image.file(
                  File(p.join(archive!.directory.path, page.href)),
                  fit: BoxFit.contain,
                  cacheWidth: 1920,
                  semanticLabel: page.text,
                ),
              )
            : VisibilityAwareImage(
                builder: (context) => Image.network(
                  server.origin.resolve('book/${page.href.split('/').map(Uri.encodeComponent).join('/')}').toString(),
                  fit: BoxFit.contain,
                  semanticLabel: page.text,
                ),
              ),
      );
    }
    return Center(
      child: ConstrainedBox(
        constraints: const BoxConstraints(maxWidth: 1040),
        child: SingleChildScrollView(
          controller: _pageScroll,
          padding: const EdgeInsets.symmetric(horizontal: 40, vertical: 24),
          child: Text(
            page.text ?? '',
            textDirection: _rtl ? TextDirection.rtl : TextDirection.ltr,
            style: const TextStyle(fontSize: 27, height: 1.45),
          ),
        ),
      ),
    );
  }
}

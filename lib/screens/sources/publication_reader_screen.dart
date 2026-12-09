import 'package:plezy/widgets/visibility_aware_image.dart';
import 'dart:async';
import 'dart:convert';
import 'dart:io';
import 'dart:math' as math;

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_inappwebview/flutter_inappwebview.dart';
import 'package:flutter_tts/flutter_tts.dart';
import 'package:material_symbols_icons/symbols.dart';
import 'package:path/path.dart' as p;
import 'package:path_provider/path_provider.dart';
import 'package:pdfrx/pdfrx.dart';
import 'package:provider/provider.dart';
import 'package:uuid/uuid.dart';
import 'package:url_launcher/url_launcher.dart';

import '../../focus/focusable_button.dart';
import '../../i18n/strings.g.dart';
import '../../i18n/locale_preferences.dart';
import '../../i18n/presentation_formats.dart';
import '../../focus/focusable_text_field.dart';
import '../../multiview/workspace_controller.dart';
import '../../multiview/workspace_models.dart';
import '../../focus/focusable_slider.dart';
import '../../focus/focusable_wrapper.dart';
import '../../services/playback_coordinator.dart';
import '../../services/ui_memory_lifecycle.dart';
import '../../sources/publication_archive.dart';
import '../../sources/comic_document.dart';
import '../../sources/content_access.dart';
import '../../sources/source_controller.dart';
import '../../sources/source_models.dart';
import '../../sources/source_playback.dart';
import '../../sources/reader_preferences.dart';
import '../../sources/scanned_publication.dart';
import '../../widgets/fold_regions.dart';
import '../../theme/mono_tokens.dart';
import '../../utils/dialogs.dart';
import '../../utils/platform_detector.dart';
import '../../utils/snackbar_helper.dart';
import '../../utils/serial_future_queue.dart';
import '../../widgets/app_icon.dart';
import '../../widgets/app_menu.dart';
import '../../widgets/dialog_action_button.dart';
import '../../widgets/focused_scroll_scaffold.dart';
import '../../widgets/focusable_list_tile.dart';
import '../games/romm_web_surface.dart';
import 'living_room_publication_screen.dart';
import 'publication_handoff.dart';
import 'source_notes_screen.dart';
import 'source_sync_screen.dart';
import 'source_widgets.dart';

class PublicationReaderScreen extends StatelessWidget {
  const PublicationReaderScreen({super.key, required this.entry, required this.file});

  final SourceEntry entry;
  final PublicationFile file;

  @override
  Widget build(BuildContext context) => PlatformDetector.usesLivingRoomPublications
      ? LivingRoomPublicationScreen(entry: entry, file: file)
      : _FullPublicationReaderScreen(entry: entry, file: file);
}

class _FullPublicationReaderScreen extends StatefulWidget {
  const _FullPublicationReaderScreen({required this.entry, required this.file});
  final SourceEntry entry;
  final PublicationFile file;
  @override
  State<_FullPublicationReaderScreen> createState() => _PublicationReaderScreenState();
}

class _PublicationReaderScreenState extends State<_FullPublicationReaderScreen> with WidgetsBindingObserver {
  SourceController? _sources;
  SourcePreviewSession? _previewSession;
  SourcePlayback? _playback;
  String? _profile;
  int _generation = 0;
  PublicationProgress? _progress;
  String? _heldProgressKey;
  int _locationVersion = 0, _savedLocationVersion = 0;
  List<BookAnnotation> _annotations = [];
  final _pdf = PdfViewerController();
  PdfTextSearcher? _pdfSearch;
  InAppWebViewController? _web;
  File? _file;
  DownloadedFileLease? _offlineFileLease;
  PublicationServer? _server;
  Uri? _url;
  Map<String, dynamic> _settings = {};
  List<Map<String, dynamic>> _toc = [], _overlays = [];
  List<Map<String, dynamic>> _authoredPdfToc = [];
  bool _loading = true, _ready = false, _disposed = false, _speaking = false, _readAlong = false;
  bool _cloudConflict = false, _readerRtl = false, _restoringPdf = false;
  String? _pdfFit;
  bool _dockContents = false;
  bool _hideReaderControls = false, _linuxEmbedded = false;
  Object? _readerSurfaceOwner;
  bool _readerSurfaceVisible = true;
  bool? _sentReaderVisibility;
  int _visibilityGeneration = 0;
  bool get _externalLinuxReader => Platform.isLinux && !_linuxEmbedded;
  Process? _linuxSpeech;
  Object? _error;
  double? _transfer;
  String _chapter = '';
  String? _selectedCFI, _selectedText, _overlayHref;
  List<String> _playingOverlayHrefs = const [];
  int _pages = 0;
  List<int> _spreadPages = const [];
  bool _fixed = false, _comic = false, _streamingComic = false, _comicText = false;
  String get _readerTitle {
    final comicTitle = widget.file.kind == SourceItemKind.comic
        ? _server?.archive.comicDocument?.metadata['Title']?.trim()
        : null;
    if (comicTitle?.isNotEmpty == true) return comicTitle!;
    // Local file entries use the filename as their title; keep its format
    // suffix in the file list but leave it out of the reading chrome.
    if (widget.entry.title == widget.file.name) return p.withoutExtension(widget.file.name);
    return widget.entry.title;
  }

  String get _preferenceKey => widget.file.kind == SourceItemKind.comic
      ? 'comicReader:${widget.entry.key}:${widget.file.progressFingerprint}'
      : 'reader';
  Object _viewZoom = 'fit-page';
  MultiviewWorkspaceController? _workspaceController;
  MultiviewWorkspaceController? _observedWorkspaceController;
  String? _workspaceSessionId;
  bool _workspaceDetached = false;
  bool _autoJoinScheduled = false;
  Timer? _saveTimer;
  Timer? _loanExpiry;
  Timer? _embeddedStartup;
  final _writes = SerialFutureQueue();
  bool _finishing = false;
  bool _finishSaved = false;
  FlutterTts? _tts;
  bool get pdf =>
      !_streamingComic &&
      (p.extension(widget.file.name).toLowerCase() == '.pdf' ||
          widget.file.mimeType.split(';').first.trim().toLowerCase() == 'application/pdf');
  bool get _previewOnly => widget.file.sampleOnly;
  bool get valid =>
      !_disposed &&
      !widget.file.loanExpired &&
      _sources?.current(_generation) == true &&
      _sources?.profileId == _profile &&
      !(_sources?.blocked ?? true);
  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
    WidgetsBinding.instance.addPostFrameCallback((_) => _open());
  }

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    final workspace = context.read<MultiviewWorkspaceController>();
    if (_observedWorkspaceController != workspace) {
      _observedWorkspaceController?.removeListener(_scheduleWorkspaceAutoJoin);
      _observedWorkspaceController = workspace;
      workspace.addListener(_scheduleWorkspaceAutoJoin);
    }
    _scheduleWorkspaceAutoJoin();
  }

  Future<void> _watchReaderRecovery() async {
    final sources = _sources;
    final profile = _profile;
    final workspace = _observedWorkspaceController;
    if (!valid || !_ready || _previewOnly || sources == null || profile == null || workspace == null) return;
    try {
      final identity = await sources.repository.recoveryIdentity(profile, widget.entry);
      if (!mounted || !valid || workspace != _observedWorkspaceController || identity == null) return;
      workspace.watchRecovery(this, () {
        if (!mounted || !valid || !_ready || _previewOnly) return null;
        return WorkspaceSessionDescriptor(
          id: 'publication:${sourceDigest('${widget.entry.key}:${widget.file.fingerprint}')}',
          kind: widget.file.kind == SourceItemKind.comic ? MultiviewMediaKind.comic : MultiviewMediaKind.publication,
          title: _readerTitle.isEmpty ? widget.file.name : _readerTitle,
          openedAt: DateTime.now(),
          resume: WorkspaceResumeTarget(
            kind: WorkspaceResumeKind.source,
            providerId: widget.entry.sourceId,
            itemId: identity,
            fileId: widget.file.fingerprint,
          ),
        );
      });
    } catch (_) {
      // best-effort: Failed identity lookup must not interrupt reading.
    }
  }

  void _markReaderReady({List<Map<String, dynamic>>? toc}) {
    if (!mounted) return;
    setState(() {
      _ready = true;
      if (toc != null) _toc = toc;
    });
    unawaited(_watchReaderRecovery());
    _sentReaderVisibility = null;
    unawaited(_syncReaderImageVisibility());
    _scheduleWorkspaceAutoJoin();
  }

  void _scheduleWorkspaceAutoJoin() {
    final workspace = _observedWorkspaceController;
    if (!mounted ||
        !_ready ||
        _autoJoinScheduled ||
        _workspaceSessionId != null ||
        _previewOnly ||
        workspace == null ||
        workspace.sessionCount == 0) {
      return;
    }
    _autoJoinScheduled = true;
    WidgetsBinding.instance.addPostFrameCallback((_) {
      _autoJoinScheduled = false;
      if (mounted && _ready && _workspaceSessionId == null && (_observedWorkspaceController?.sessionCount ?? 0) > 0) {
        _toggleReaderWorkspace();
      }
    });
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    unawaited(_syncReaderImageVisibility(state));
    if (state == AppLifecycleState.resumed && widget.file.loanExpired) {
      _profileChanged(force: true);
      return;
    }
    if (state == AppLifecycleState.inactive || state == AppLifecycleState.paused) {
      unawaited(_flush());
      unawaited(_stopSpeech());
    }
  }

  bool get _readerImagesVisible => _readerSurfaceVisible && hasVisibleUi(WidgetsBinding.instance.lifecycleState);

  void _observeReaderSurface(Object owner, bool visible) {
    _readerSurfaceOwner = owner;
    _readerSurfaceVisible = visible;
    unawaited(_syncReaderImageVisibility());
  }

  void _releaseReaderSurface(Object owner) {
    if (!identical(owner, _readerSurfaceOwner)) return;
    _readerSurfaceOwner = null;
    _readerSurfaceVisible = false;
    unawaited(_syncReaderImageVisibility());
  }

  Future<void> _syncReaderImageVisibility([AppLifecycleState? state]) async {
    // A Linux system browser owns its visibility independently of Flutter.
    // The embedded Linux surface uses the same loopback bridge as other calls.
    if (!_ready || !valid || pdf || _externalLinuxReader) return;
    final visible = _readerSurfaceVisible && hasVisibleUi(state ?? WidgetsBinding.instance.lifecycleState);
    if (_sentReaderVisibility == visible) return;
    _sentReaderVisibility = visible;
    final generation = ++_visibilityGeneration;
    try {
      await _js('visibility', visible);
    } catch (_) {
      // Best effort while a WebView is being retired; the next ready/lifecycle
      // transition retries, while document visibility also owns image release.
      if (generation == _visibilityGeneration) _sentReaderVisibility = null;
    }
  }

  void _toggleReaderWorkspace() {
    if (_linuxEmbedded) return;
    if (_previewOnly) return;
    final controller = _workspaceController ?? context.read<MultiviewWorkspaceController>();
    final existingId = _workspaceSessionId;
    if (existingId != null) {
      if (_workspaceDetached) {
        if (controller.isRestored(existingId)) {
          controller.showSessionInWorkspace(existingId);
          setState(() => _workspaceDetached = true);
        } else {
          controller.restore(existingId);
        }
      } else if (controller.showSessionInWorkspace(existingId)) {
        setState(() => _workspaceDetached = true);
      }
      return;
    }

    final idSeed = '${widget.entry.key}:${widget.file.fingerprint}';
    final id = 'publication:${sourceDigest(idSeed)}';
    final navigator = Navigator.of(context);
    final readerRoute = ModalRoute.of(context);
    _workspaceController = controller;
    _workspaceSessionId = id;
    _workspaceDetached = true;
    final descriptor = WorkspaceSessionDescriptor(
      id: id,
      kind: widget.file.kind == SourceItemKind.comic ? MultiviewMediaKind.comic : MultiviewMediaKind.publication,
      title: widget.entry.title.trim().isEmpty ? t.common.unknown : widget.entry.title,
      subtitle: widget.file.name,
      mediaKey: sourceDigest(idSeed),
      progressOwner: sourceDigest('${_profile ?? 'profile'}:${widget.entry.key}:${widget.file.progressFingerprint}'),
      hasAudio: _speaking || _readAlong,
      hasVideo: false,
      openedAt: DateTime.now(),
    );
    final registered = controller.register(
      WorkspaceSurfaceRegistration(
        descriptor: descriptor,
        buildSurface: _buildReaderSurface,
        onRestore: () {
          WidgetsBinding.instance.addPostFrameCallback((_) {
            if (!mounted || _workspaceSessionId != id) return;
            setState(() => _workspaceDetached = false);
            final route = readerRoute;
            if (navigator.mounted && route?.isActive == true) {
              navigator.popUntil((candidate) => identical(candidate, route));
            }
          });
        },
        onClose: () {
          final route = readerRoute;
          if (!navigator.mounted || route?.isActive != true) return;
          if (route!.isCurrent) {
            navigator.pop();
          } else {
            navigator.removeRoute(route);
          }
        },
        onAudioOwnershipChanged: _onReaderAudioOwnershipChanged,
      ),
    );
    if (!registered) {
      _workspaceSessionId = null;
      _workspaceController = null;
      _workspaceDetached = false;
    } else {
      setState(() {});
    }
  }

  void _syncReaderWorkspaceAudioCapability() {
    final id = _workspaceSessionId;
    final controller = _workspaceController;
    if (id == null || controller == null) return;
    final registration = controller.session(id);
    if (registration == null) return;
    controller.updateDescriptor(registration.descriptor.copyWith(hasAudio: _speaking || _readAlong));
  }

  Future<void> _onReaderAudioOwnershipChanged(bool enabled) async {
    if (_readAlong) await _playback?.setWorkspaceAudioEnabled(enabled);
    if (!enabled && _speaking) await _stopSpeech();
  }

  Future<String?> _requestComicPassword({required bool rejected}) async {
    final controller = TextEditingController();
    try {
      return await showDialog<String>(
        context: context,
        builder: (dialogContext) => AlertDialog(
          title: Text(t.fileSources.comicPasswordPromptTitle),
          content: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(t.fileSources.comicPasswordPromptHelp),
              if (rejected) ...[const SizedBox(height: 12), Text(t.fileSources.comicPasswordRetryHelp)],
              const SizedBox(height: 12),
              FocusableTextField(
                controller: controller,
                autofocus: true,
                obscureText: true,
                maxLines: 1,
                textInputAction: TextInputAction.done,
                onSubmitted: (_) => Navigator.of(dialogContext).pop(controller.text),
                decoration: InputDecoration(labelText: t.fileSources.comicPasswordField),
              ),
            ],
          ),
          actions: [
            DialogActionButton(onPressed: () => Navigator.of(dialogContext).pop(), label: t.common.cancel),
            DialogActionButton(
              onPressed: () => Navigator.of(dialogContext).pop(controller.text),
              label: t.fileSources.comicPasswordOpen,
              isPrimary: true,
            ),
          ],
        ),
      );
    } finally {
      controller.clear();
      controller.dispose();
    }
  }

  Future<PublicationArchive> _openLocalComicArchive(File file, Directory temporary) async {
    const maxPasswordAttempts = 3;
    String? password;
    var submittedPasswords = 0;
    try {
      while (true) {
        try {
          return await PublicationArchive.open(file, temporary, comic: true, password: password);
        } on SourceException catch (error) {
          final needsPassword = error.reason == SourceFailure.passwordRequired;
          final rejectedPassword = error.reason == SourceFailure.passwordRejected;
          if (!needsPassword && !rejectedPassword) rethrow;
          if (rejectedPassword && submittedPasswords >= maxPasswordAttempts) rethrow;
          if (!valid) throw const SourceException(SourceFailure.cancelled);

          final entered = await _requestComicPassword(rejected: rejectedPassword);
          if (entered == null || !valid) throw const SourceException(SourceFailure.cancelled);
          password = entered;
          submittedPasswords++;
        }
      }
    } finally {
      // The archive reader receives the password only for this open attempt.
      password = null;
    }
  }

  Future<void> _open() async {
    try {
      if (!PlatformDetector.canReadPublications) throw const SourceException(SourceFailure.unsupported);
      final expiry = widget.file.loanUntil;
      if (expiry != null) {
        if (widget.file.loanExpired) throw const SourceException(SourceFailure.permission);
        _loanExpiry?.cancel();
        _loanExpiry = Timer(
          Duration(milliseconds: expiry - DateTime.now().millisecondsSinceEpoch),
          () => _profileChanged(force: true),
        );
      }
      final sources = context.read<SourceController>();
      _sources = sources;
      _playback = context.read<SourcePlayback>();
      await sources.ready;
      if (!mounted) return;
      sources.requireSession();
      _profile = sources.profileId;
      _generation = sources.generation;
      sources.addListener(_profileChanged);
      PlaybackCoordinator.instance.registerNarrationSession(_stopSpeech);
      if (!_previewOnly) {
        final initial = PublicationProgress(
          entryKey: widget.entry.key,
          edition: widget.file.progressFingerprint,
          mode: PublicationMode.reading,
          session: const Uuid().v4(),
        );
        _progress = await sources.openProgress(widget.entry, initial);
        if (!valid) return;
        if (sources.cloudConflict(initial.key)) {
          _cloudConflict = true;
          throw const SourceException(SourceFailure.conflict);
        }
        sources.holdProgress(initial.key);
        _heldProgressKey = initial.key;
        if (await sources.repository.remoteConflict(_profile!, initial.key) != null) {
          _cloudConflict = true;
          throw const SourceException(SourceFailure.conflict);
        }
      }
      final defaults = await sources.repository.preference(_profile!, 'reader');
      if (!valid) return;
      _settings = normalizeReaderPreferences({
        ...defaults,
        if (_preferenceKey != 'reader') ...await sources.repository.preference(_profile!, _preferenceKey),
      });
      _annotations = _previewOnly
          ? []
          : (await sources.repository.annotations(
              _profile!,
              widget.entry.key,
            )).where((a) => a.edition == widget.file.progressFingerprint && a.mode == PublicationMode.reading).toList();
      final temp = await getTemporaryDirectory();
      final offlineFileLease = _previewOnly || widget.file.loanUntil != null
          ? null
          : await sources.downloads.acquireLocal(_profile!, widget.entry.sourceId, widget.file);
      _offlineFileLease = offlineFileLease;
      final cached = offlineFileLease?.file;
      ComicPageSource? pages;
      if (cached == null &&
          !_previewOnly &&
          widget.file.loanUntil == null &&
          sources.sources.any((s) => s.id == widget.entry.sourceId)) {
        try {
          pages = await sources.adapter(widget.entry.sourceId).comicPages(widget.file);
        } on SourceException catch (error) {
          // Some servers expose acquisitions without enabling their page API.
          // Authentication, malformed data and session errors still surface.
          if (widget.file.streamOnly ||
              !const {SourceFailure.unavailable, SourceFailure.unsupported}.contains(error.reason)) {
            rethrow;
          }
        }
      }
      if (!valid) {
        await _releaseOfflineFileLease();
        return;
      }
      if (pages == null) {
        if ((_previewOnly || widget.file.loanUntil != null) && cached == null) {
          _previewSession = _previewOnly
              ? sources.beginPreview(widget.entry, widget.file)
              : sources.beginPeriodicalLoan(widget.entry, widget.file);
          _file = await _previewSession!.open();
        } else {
          _file = cached ?? await sources.content(widget.entry, widget.file);
          if (offlineFileLease == null) {
            await _holdOfflineFile(sources);
          }
        }
      }
      if (!valid) {
        await _releaseOfflineFileLease();
        return;
      }
      _streamingComic = pages != null;
      if (!pdf || pages != null) {
        final archive = pages != null
            ? await PublicationArchive.stream(pages, temp)
            : widget.file.kind == SourceItemKind.comic
            ? await _openLocalComicArchive(_file!, temp)
            : await PublicationArchive.open(_file!, temp);
        if (!valid) {
          await archive.close();
          return;
        }
        _server = PublicationServer(archive, valid: () => valid, onEvent: Platform.isLinux ? _bridge : null);
        _url = await _server!.start();
        if (Platform.isLinux) {
          _linuxEmbedded = await RommWebSurface.publicationAvailable();
          if (!valid) return;
          _url = _url!.replace(queryParameters: {_linuxEmbedded ? 'embedded' : 'external': '1'});
          if (_linuxEmbedded) {
            _embeddedStartup?.cancel();
            _embeddedStartup = Timer(const Duration(seconds: 20), _useLinuxBrowserFallback);
          } else {
            await _launchBrowserReader();
          }
        }
      }
      if (valid && mounted) setState(() => _loading = false);
    } catch (e) {
      final preview = _previewSession;
      _previewSession = null;
      if (preview != null) await preview.dispose();
      await _releaseOfflineFileLease();
      if (mounted) {
        setState(() {
          _error = e;
          _loading = false;
        });
      }
    }
  }

  void _profileChanged({bool force = false}) {
    if (force || !valid) {
      unawaited(_stopSpeech());
      unawaited(_server?.close());
      unawaited(_previewSession?.dispose());
      unawaited(_releaseOfflineFileLease());
      if (mounted) {
        setState(
          () => _error = SourceException(
            widget.file.loanExpired || force ? SourceFailure.permission : SourceFailure.cancelled,
          ),
        );
      }
    }
  }

  Future<void> _launchBrowserReader() async {
    final url = _url;
    await _server?.disconnectBrowser();
    if (url == null || !await launchUrl(url, mode: LaunchMode.externalApplication)) {
      throw const SourceException(SourceFailure.unavailable);
    }
  }

  void _useLinuxBrowserFallback() {
    if (!mounted || !_linuxEmbedded || !valid) return;
    _embeddedStartup?.cancel();
    setState(() {
      _ready = false;
      _linuxEmbedded = false;
      _url = _url!.replace(queryParameters: {'external': '1'});
    });
  }

  Future<void> _retryOpen() async {
    if (_loading || _disposed) return;
    final sources = _sources, held = _heldProgressKey;
    setState(() {
      _loading = true;
      _ready = false;
      _error = null;
      _cloudConflict = false;
      _transfer = null;
    });
    _saveTimer?.cancel();
    await _writes.settled;
    sources?.removeListener(_profileChanged);
    PlaybackCoordinator.instance.unregisterNarrationSession(_stopSpeech);
    await _stopSpeech();
    final playback = _playback;
    if (playback?.entry?.key == widget.entry.key &&
        playback?.files.firstOrNull?.id.startsWith('overlay:${widget.file.fingerprint}:') == true) {
      final key = playback?.progress?.key;
      if (key != null) await playback?.stopIfProgress(key);
      playback?.removeListener(_followAudio);
      _readAlong = false;
    }
    await _releaseOfflineFileLease();
    _pdf.removeListener(_recordPdfView);
    _pdfSearch?.dispose();
    _pdfSearch = null;
    await _server?.close();
    _server = null;
    _web = null;
    _url = null;
    if (held != null) sources?.releaseProgress(held);
    _heldProgressKey = null;
    if (mounted && !_disposed) await _open();
  }

  Future<void> _holdOfflineFile(SourceController sources) async {
    final profile = _profile;
    if (profile == null || !valid) return;
    final lease = await sources.downloads.acquireLocal(profile, widget.entry.sourceId, widget.file);
    if (lease == null) return;
    if (!valid || (_file != null && _file!.path != lease.file.path)) {
      await lease.release();
      return;
    }
    _offlineFileLease = lease;
  }

  Future<void> _releaseOfflineFileLease() async {
    final lease = _offlineFileLease;
    _offlineFileLease = null;
    await lease?.release();
  }

  Future<dynamic> _js(String method, [Object? argument]) async {
    if (!valid) return null;
    if (Platform.isLinux) return _server?.execute(method, argument);
    if (_web == null) return null;
    final result = await _web!.callAsyncJavaScript(
      functionBody: 'return await window.publication[method](argument);',
      arguments: {'method': method, 'argument': argument},
    );
    if (result?.error != null) throw const SourceException(SourceFailure.invalidData);
    return result?.value;
  }

  ({double pane, double gap})? _bookFold;

  Widget _readerViewport(Widget body) => FoldRegionBuilder(
    builder: (context, regions) {
      var viewport = regions.largest;
      ({double pane, double gap})? fold;
      final pages = regions.usable(width: 180, height: 150)..sort((a, b) => a.left.compareTo(b.left));
      final comic = _comic || widget.file.kind == SourceItemKind.comic;
      final spread = comic
          ? _settings['comicMode'] == 'paged' &&
                _settings['splitWide'] != true &&
                _settings['spread'] != 'single' &&
                _settings['zoom'] == 'fit-page'
          : !pdf && !_fixed && _settings['scrolled'] != true && _settings['columns'] == 2;
      if (spread &&
          !_dockContents &&
          pages.length == 2 &&
          pages.first.right <= pages.last.left &&
          pages.first.top == pages.last.top) {
        final left = pages.first, right = pages.last;
        final width = math.min(left.width, right.width);
        viewport = Rect.fromLTRB(left.right - width, left.top, right.left + width, math.min(left.bottom, right.bottom));
        fold = (pane: width, gap: right.left - left.right);
      }
      if (_bookFold != fold) {
        _bookFold = fold;
        WidgetsBinding.instance.addPostFrameCallback((_) {
          if (mounted &&
              this.context.mounted &&
              valid &&
              _ready &&
              _bookFold == fold &&
              (_web != null || _linuxEmbedded)) {
            unawaited(
              sourceAction(this.context, () async {
                await _js('settings', readerSettings());
              }),
            );
          }
        });
      }
      Rect? contents;
      if (_dockContents && _ready && (_toc.isNotEmpty || pdf) && (pdf || !_externalLinuxReader)) {
        if (regions.divided) {
          contents = pages.where((page) => page != viewport).firstOrNull;
        } else if (viewport.width >= 800) {
          final width = viewport.width * .26;
          final rtl = Directionality.of(context) == TextDirection.rtl;
          if (rtl) {
            contents = Rect.fromLTRB(viewport.right - width, viewport.top, viewport.right, viewport.bottom);
            viewport = Rect.fromLTRB(viewport.left, viewport.top, contents.left, viewport.bottom);
          } else {
            contents = Rect.fromLTRB(viewport.left, viewport.top, viewport.left + width, viewport.bottom);
            viewport = Rect.fromLTRB(contents.right, viewport.top, viewport.right, viewport.bottom);
          }
        }
      }
      return Stack(
        children: [
          regions.place(context, viewport, body, key: const ValueKey('publication-viewport')),
          if (contents != null)
            regions.place(
              context,
              contents,
              ColoredBox(
                color: Theme.of(context).colorScheme.surfaceContainer,
                child: ListView.builder(
                  primary: false,
                  itemCount: _toc.isEmpty && pdf ? _pages : _toc.length,
                  itemBuilder: (context, i) {
                    if (_toc.isEmpty && pdf) {
                      final page = i + 1;
                      return FocusableListTile(
                        title: Text(t.fileSources.page(number: formatCount(page))),
                        leading: SizedBox(
                          width: 48,
                          height: 56,
                          child: PdfPageView(document: _pdf.document, pageNumber: page, maximumDpi: 50),
                        ),
                        selected: _progress?.locator?.page == page,
                        onTap: () => sourceAction(context, () => _openContentsItem({'page': page})),
                      );
                    }
                    final item = _toc[i];
                    return FocusableListTile(
                      title: Text(
                        item['title'] as String? ?? t.fileSources.page(number: i + 1),
                        maxLines: 2,
                        overflow: TextOverflow.ellipsis,
                      ),
                      selected: pdf
                          ? _progress?.locator?.page == item['page']
                          : _progress?.locator?.href == item['href'],
                      onTap: () => sourceAction(context, () => _openContentsItem(item)),
                    );
                  },
                ),
              ),
            ),
        ],
      );
    },
  );

  Map<String, dynamic> readerSettings() {
    final theme = tokens(context), choice = _settings['theme'] ?? 'app';
    final dark = choice == 'night' || choice == 'app' && Theme.of(context).brightness == Brightness.dark;
    String hex(Color c) => '#${c.toARGB32().toRadixString(16).substring(2)}';
    final background = switch (choice) {
      'paper' => '#faf8f3',
      'sepia' => '#efe4cf',
      'night' => '#131313',
      _ => hex(theme.bg),
    };
    final foreground = switch (choice) {
      'paper' => '#202020',
      'sepia' => '#342e24',
      'night' => '#e7e4dc',
      _ => hex(theme.text),
    };
    return {
      ..._settings,
      'foldPane': _bookFold?.pane,
      'foldGap': _bookFold?.gap,
      'dark': dark,
      'background': background,
      'foreground': foreground,
      'reduceMotion': MediaQuery.disableAnimationsOf(context),
      'textScale': MediaQuery.textScalerOf(context).scale(20) / 20,
    };
  }

  Future<void> _bridge(List<dynamic> args) async {
    if (!valid || args.length != 1) return;
    final message = sourceMap(args.first);
    switch (message['type']) {
      case 'engineReady':
        await _js('open', {
          'title': _readerTitle,
          'interfaceLocale': LocaleSettings.currentLocale.languageTag,
          'formattingLocale': LocalePreferences.formattingLocaleName.replaceAll('_', '-'),
          'interfaceDirection': Directionality.of(context) == TextDirection.rtl ? 'rtl' : 'ltr',
          'previewOnly': _previewOnly,
          'visible': _externalLinuxReader || _readerImagesVisible,
          'cfi': _progress?.locator?.cfi,
          'page': _progress?.locator?.page,
          'settings': readerSettings(),
          'iconStyle': {'fill': AppIconDefaults.fill, 'weight': AppIconDefaults.weight},
          'icons': {
            'zoomIn': Symbols.zoom_in_rounded.codePoint,
            'zoomOut': Symbols.zoom_out_rounded.codePoint,
            'fitPage': Symbols.fit_screen_rounded.codePoint,
            'page': Symbols.numbers_rounded.codePoint,
            'prev': Symbols.chevron_left_rounded.codePoint,
            'next': Symbols.chevron_right_rounded.codePoint,
            'toc': Symbols.format_list_bulleted_rounded.codePoint,
            'search': Symbols.search_rounded.codePoint,
            'note': Symbols.bookmarks_rounded.codePoint,
            'settings': Symbols.text_fields_rounded.codePoint,
            'full': Symbols.fullscreen_rounded.codePoint,
            'speak': Symbols.record_voice_over_rounded.codePoint,
          },
          'labels': {
            'more': t.common.options,
            'zoomIn': t.fileSources.zoomIn,
            'zoomOut': t.fileSources.zoomOut,
            'zoom': t.fileSources.zoom,
            'actualSize': t.fileSources.actualSize,
            'font': t.fileSources.font,
            'serif': t.fileSources.serif,
            'sans': t.fileSources.sans,
            'mono': t.fileSources.mono,
            'theme': t.fileSources.readerTheme,
            'app': t.fileSources.appTheme,
            'paper': t.fileSources.paper,
            'sepia': t.fileSources.sepia,
            'night': t.fileSources.night,
            'lineHeight': t.fileSources.lineHeight,
            'margin': t.fileSources.margin,
            'justify': t.fileSources.justify,
            'reset': t.fileSources.resetReader,
            'fitPage': t.fileSources.fitPage,
            'fitWidth': t.fileSources.fitWidth,
            'fitHeight': t.comics.fitHeight,
            'comicMode': t.comics.readingMode,
            'panels': t.viewing.guidedPanels,
            'paged': t.comics.paged,
            'webtoon': t.comics.webtoon,
            'soloPage': t.viewing.soloPage,
            'pairPage': t.viewing.pairPage,
            'coverAlone': t.comics.coverAlone,
            'splitWide': t.comics.splitWide,
            'thumbnails': t.comics.thumbnails,
            'comicHelp': '${t.fileSources.readerControlsHelp}\n\n${t.comics.controlsHelp}',
            'retry': t.common.retry,

            'pageLayout': t.fileSources.pageLayout,
            'singlePage': t.fileSources.singlePage,
            'twoPages': t.fileSources.twoPages,
            'readingDirection': t.fileSources.readingDirection,
            'automatic': t.fileSources.automatic,
            'leftToRight': t.fileSources.leftToRight,
            'rightToLeft': t.fileSources.rightToLeft,
            'imagePage': t.fileSources.imagePage,
            'goToPage': t.fileSources.goToPage,
            'goToSection': t.fileSources.goToSection,
            'letterSpacing': t.fileSources.letterSpacing,
            'wordSpacing': t.fileSources.wordSpacing,
            'prev': t.fileSources.previousPage,
            'next': t.fileSources.nextPage,
            'toc': t.fileSources.contents,
            'search': t.fileSources.searchBook,
            'note': t.fileSources.bookmarks,
            'notes': t.fileSources.bookmarks,
            'addNote': t.fileSources.note,
            'bookmark': t.fileSources.bookmark,
            'settings': t.fileSources.readerSettings,
            'full': t.fileSources.fullscreen,
            'speak': t.fileSources.readAloud,
            'close': t.fileSources.close,
            'save': t.fileSources.save,
            'fontSize': t.fileSources.fontSize,
            'columns': t.fileSources.columns,
            'scrolled': t.fileSources.scroll,
            'on': t.fileSources.on,
            'off': t.common.off,
            'error': t.fileSources.errorUnavailable,
            'disconnected': t.fileSources.errorCancelled,
            'noMatches': t.fileSources.noMatches,
            'pageRange': t.fileSources.pageRange(count: '{count}'),
          },
          'annotations': _annotations
              .where((a) => a.locator?.cfi != null)
              .map((a) => {'id': a.id, 'value': a.locator!.cfi, 'color': a.color, 'note': a.note, 'quote': a.quote})
              .toList(),
        });
      case 'cover':
        final data = message['data'] as String?;
        if (data != null && data.length < 6 * 1024 * 1024 && data.contains(',')) {
          await _sources!.saveCover(widget.entry, base64Decode(data.split(',').last));
        }
      case 'ready':
        _embeddedStartup?.cancel();
        _comic = message['comic'] == true;
        _comicText = message['textAvailable'] == true;
        _toc = sourceList(message['toc']).map(sourceMap).toList();
        _overlays = sourceList(
          message['overlays'],
        ).take(100000).map(sourceMap).where((m) => _server!.archive.files.containsKey(m['audio'])).toList();
        _markReaderReady();
      case 'location':
        _selectedCFI = null;
        _selectedText = null;
        if (_progress == null) return;
        _spreadPages = sourceList(
          message['spreadPages'],
        ).whereType<int>().where((i) => i >= 0 && i < 100000).take(2).toList();
        final fraction = (message['fraction'] as num?)?.toDouble() ?? 0;
        _progress = _progress!.copyWith(
          locator: ReadingLocator(
            cfi: message['cfi'] as String?,
            href: message['href'] as String? ?? '',
            page: (sourceInt(message['section']) ?? 0) + 1,
            progression: fraction,
            text: message['text'] as String? ?? '',
          ),
          fraction: fraction,
        );
        if (mounted) setState(() => _chapter = message['title'] as String? ?? '');
        _scheduleSave();
      case 'selection':
        if (mounted) {
          setState(() {
            _selectedCFI = message['cfi'] as String?;
            _selectedText = message['quote'] as String?;
          });
        }
      case 'viewState':
        if (mounted) {
          setState(() {
            _fixed = message['fixed'] == true;
            _readerRtl = message['rtl'] == true;
            _pages = sourceInt(message['pages']) ?? 0;
            _viewZoom = message['zoom'] is num ? message['zoom'] as num : '${message['zoom'] ?? 'fit-page'}';
          });
        }
      case 'readerSetting':
        final key = message['key'];
        if (key == 'fontSize' || key == 'zoom') {
          final value = message['value'];
          if (value is num && value.isFinite) {
            _settings['$key'] = value.clamp(key == 'zoom' ? .25 : 12, key == 'zoom' ? 6 : 72);
          }
          if (key == 'zoom' && const ['fit-page', 'fit-width', 'fit-height'].contains(value)) _settings['zoom'] = value;
          if (!_previewOnly) await _sources!.repository.savePreference(_profile!, _preferenceKey, _settings);
        }
      case 'browserSettings':
        final value = sourceMap(message['settings']);
        _settings = normalizeReaderPreferences(message['reset'] == true ? {} : {..._settings, ...value});
        if (!_previewOnly) await _sources!.repository.savePreference(_profile!, _preferenceKey, _settings);
        await _js('settings', readerSettings());
      case 'browserSpeech':
        if (Platform.isLinux) {
          if (message['stop'] == true) {
            await _stopSpeech();
            return;
          }
          final speechAvailable = await _js('canSpeak');
          if (speechAvailable != true || !valid) return;
          await _playback!.stop();
          await PlaybackCoordinator.instance.claimFiles(preserveWorkspaceVideo: true, preserveWorkspaceMusic: true);
          if (valid) await _js('toggleSpeech');
        }
      case 'saveNote':
        if (_previewOnly) return;
        final cfi = message['cfi'] as String? ?? _progress?.locator?.cfi;
        if (cfi == null || cfi.length > 8192) return;
        final annotation = BookAnnotation(
          id: const Uuid().v4(),
          entryKey: widget.entry.key,
          edition: widget.file.progressFingerprint,
          mode: PublicationMode.reading,
          locator: ReadingLocator(cfi: cfi, href: _progress?.locator?.href ?? ''),
          note: (message['note'] as String? ?? '').substring(
            0,
            (message['note'] as String? ?? '').length.clamp(0, 10000),
          ),
          quote: (message['quote'] as String? ?? '').substring(
            0,
            (message['quote'] as String? ?? '').length.clamp(0, 10000),
          ),
          updatedAt: DateTime.now().millisecondsSinceEpoch,
        );
        await _sources!.repository.saveAnnotation(_profile!, annotation);
        _annotations.add(annotation);
        await _js('annotate', {
          'id': annotation.id,
          'value': cfi,
          'color': annotation.color,
          'note': annotation.note,
          'quote': annotation.quote,
        });
      case 'annotation':
        final note = _annotations.where((a) => a.locator?.cfi == message['cfi']).firstOrNull;
        if (note != null) await _addNote(existing: note);
      case 'externalLink':
        if (mounted) showSnackBar(context, t.fileSources.externalBlocked);
      case 'escape':
        if (mounted) await Navigator.maybePop(context);
    }
  }

  void _scheduleSave() {
    _locationVersion++;
    _saveTimer?.cancel();
    _saveTimer = Timer(const Duration(milliseconds: 700), () => unawaited(_flush()));
  }

  Future<bool> _flush({bool finish = false}) {
    _saveTimer?.cancel();
    final snapshot = _progress, profile = _profile, sources = _sources;
    if (snapshot == null || profile == null || sources == null || _finishSaved || (_finishing && !finish)) {
      return Future.value(false);
    }
    final locationVersion = _locationVersion;
    return _writes.run(() async {
      if (!finish && locationVersion <= _savedLocationVersion) return false;
      try {
        final saved = await sources.repository.saveProgress(
          profile,
          snapshot.copyWith(revision: _progress?.revision ?? snapshot.revision, finished: finish || snapshot.finished),
        );
        // Preserve cursor changes received while this snapshot was being saved.
        _progress = _progress?.copyWith(revision: saved.revision, updatedAt: saved.updatedAt, finished: saved.finished);
        _savedLocationVersion = locationVersion;
        if (finish) _finishSaved = true;
        if (valid) sources.scheduleSync();
        return true;
      } catch (error) {
        if (mounted && valid) showErrorSnackBar(context, sourceFailureText(error));
        return false;
      }
    });
  }

  Future<void> _addNote({BookAnnotation? existing, String? quote}) async {
    if (!valid || _progress == null || _previewOnly) return;
    final selected = existing?.quote ?? quote ?? _selectedText ?? '';
    final cfi = existing?.locator?.cfi ?? _selectedCFI ?? _progress!.locator?.cfi;
    final locator =
        existing?.locator ??
        ReadingLocator(
          cfi: cfi,
          href: _progress!.locator?.href ?? '',
          page: _progress!.locator?.page,
          progression: _progress!.fraction,
          text: selected,
        );
    final note = await editSourceNote(context, initial: existing?.note ?? '', quote: selected);
    if (note == null || !valid) return;
    final annotation = BookAnnotation(
      id: existing?.id ?? const Uuid().v4(),
      entryKey: widget.entry.key,
      edition: widget.file.progressFingerprint,
      mode: PublicationMode.reading,
      locator: locator,
      note: note,
      quote: selected,
      updatedAt: DateTime.now().millisecondsSinceEpoch,
    );
    await _sources!.repository.saveAnnotation(_profile!, annotation);
    _annotations.removeWhere((a) => a.id == annotation.id);
    _annotations.add(annotation);
    if (cfi != null) await _js('annotate', {'value': cfi, 'color': annotation.color});
    if (mounted) {
      setState(() {
        _selectedCFI = null;
        _selectedText = null;
      });
    }
  }

  Future<void> _notes() async {
    final annotation = await Navigator.push<BookAnnotation>(
      context,
      MaterialPageRoute(
        builder: (_) => SourceNotesScreen(
          entry: widget.entry,
          edition: widget.file.progressFingerprint,
          mode: PublicationMode.reading,
        ),
      ),
    );
    if (!valid) return;
    final latest = (await _sources!.repository.annotations(
      _profile!,
      widget.entry.key,
    )).where((a) => a.edition == widget.file.progressFingerprint).toList();
    for (final removed in _annotations.where((a) => !latest.any((n) => n.id == a.id))) {
      if (removed.locator?.cfi != null) await _js('remove', removed.locator!.cfi);
    }
    _annotations = latest;
    if (annotation == null) return;
    if (pdf && annotation.locator?.page != null) {
      await _pdf.goToPage(pageNumber: annotation.locator!.page!);
    } else if (annotation.locator?.cfi != null) {
      await _js('goTo', annotation.locator!.cfi);
    }
  }

  Duration get _motionDuration =>
      MediaQuery.disableAnimationsOf(context) ? Duration.zero : const Duration(milliseconds: 150);
  Future<void> _zoom(String action) async {
    if (!_ready) return;
    if (!pdf) {
      await _js('zoom', action);
      return;
    }
    if (!_pdf.isReady) return;
    _pdfFit = const {'fit-page', 'fit-width', 'actual'}.contains(action) ? action : null;
    switch (action) {
      case 'in':
        await _pdf.zoomUp(duration: _motionDuration);
      case 'out':
        await _pdf.zoomDown(duration: _motionDuration);
      case 'fit-width':
        await _pdf.goTo(_pdf.calcMatrixFitWidthForPage(pageNumber: _pdf.pageNumber ?? 1), duration: _motionDuration);
      case 'actual':
        await _pdf.setZoom(_pdf.centerPosition, 1, duration: _motionDuration);
      default:
        await _pdf.goTo(_pdf.calcMatrixForFit(pageNumber: _pdf.pageNumber ?? 1), duration: _motionDuration);
    }
    if (mounted) setState(() => _viewZoom = _pdf.currentZoom);
    _recordPdfView();
  }

  Future<void> _jumpToPage() async {
    if (_pages < 1) return;
    final actionLabel = pdf || _fixed ? t.fileSources.goToPage : t.fileSources.goToSection;
    final input = TextEditingController(
      text: formatDecimal(pdf ? _pdf.pageNumber ?? 1 : (_progress?.locator?.page ?? 1), maximumDecimals: 0),
    );
    final form = GlobalKey<FormState>();
    final page = await showScopedDialog<int>(
      context: context,
      builder: (context) => AlertDialog(
        title: Text(actionLabel),
        content: Form(
          key: form,
          child: FocusableTextFormField(
            controller: input,
            autofocus: true,
            keyboardType: TextInputType.number,
            textInputAction: TextInputAction.done,
            textDirection: TextDirection.ltr,
            decoration: InputDecoration(helperText: t.fileSources.pageRange(count: formatCount(_pages))),
            validator: (value) {
              final n = parseLocalizedInteger(value ?? '');
              return n != null && n >= 1 && n <= _pages ? null : t.fileSources.pageRange(count: formatCount(_pages));
            },
            onFieldSubmitted: (_) {
              if (form.currentState!.validate()) Navigator.pop(context, parseLocalizedInteger(input.text));
            },
          ),
        ),
        actions: [
          DialogActionButton(onPressed: () => Navigator.pop(context), label: t.fileSources.cancel),
          DialogActionButton(
            onPressed: () {
              if (form.currentState!.validate()) Navigator.pop(context, parseLocalizedInteger(input.text));
            },
            label: actionLabel,
            isPrimary: true,
          ),
        ],
      ),
    );
    unawaited(Future<void>.delayed(const Duration(seconds: 1), input.dispose));
    if (!valid || page == null) return;
    if (pdf) {
      await _pdf.goToPage(pageNumber: page, duration: _motionDuration);
    } else {
      await _js('page', page);
    }
  }

  Future<void> _navigate(bool next) async {
    await _stopSpeech();
    if (pdf) {
      if (_pdf.isReady) await _pdf.goToPage(pageNumber: ((_pdf.pageNumber ?? 1) + (next ? 1 : -1)).clamp(1, _pages));
    } else {
      await _js(next ? 'next' : 'prev');
    }
  }

  Future<void> _contents() async {
    final media = MediaQuery.of(context);
    if ((_toc.isNotEmpty || pdf) &&
        (pdf || !_externalLinuxReader) &&
        (media.size.width >= 800 || media.displayFeatures.isNotEmpty)) {
      setState(() => _dockContents = !_dockContents);
      return;
    }
    final target = await Navigator.push<Map<String, dynamic>>(
      context,
      MaterialPageRoute(
        builder: (_) => _ReaderContents(
          items: _toc,
          comic: _comic,
          document: pdf && _pdf.isReady ? _pdf.document : null,
          origin: _server?.origin,
          currentPage: _progress?.locator?.page ?? 1,
        ),
      ),
    );
    if (!valid || target == null) return;
    await _openContentsItem(target);
  }

  Future<void> _openContentsItem(Map<String, dynamic> target) async {
    if (!valid) return;
    if (pdf) {
      await _pdf.goToPage(pageNumber: sourceInt(target['page']) ?? 1);
    } else {
      await _js('goTo', target['href']);
    }
  }

  Future<void> _search() async {
    if (pdf) {
      if (!_pdf.isReady) return;
      _pdfSearch ??= PdfTextSearcher(_pdf);
      await Navigator.push(context, MaterialPageRoute(builder: (_) => _PdfSearchScreen(search: _pdfSearch!)));
    } else {
      final cfi = await Navigator.push<String>(
        context,
        MaterialPageRoute(
          builder: (_) =>
              _BookSearchScreen(search: (q) async => sourceList(await _js('search', q)).map(sourceMap).toList()),
        ),
      );
      if (cfi != null && valid) await _js('goTo', cfi);
    }
  }

  Future<void> _openPdfText() async {
    if (!_pdf.isReady) return;
    final pages = _pdf.document.pages.length;
    if (pages == 0) return;
    final page = _pdf.pageNumber ?? 1;
    final selected = await Navigator.push<int>(
      context,
      MaterialPageRoute(
        builder: (_) => _PdfPageTextScreen(
          initialPage: page,
          pageCount: pages,
          loadPage: _loadPdfPageText,
          recognizePage:
              (ScannedPublication.desktopOcr || Platform.isIOS || Platform.isAndroid) && !PlatformDetector.isTVDevice()
              ? _recognizePdfPage
              : null,
          importContents: _previewOnly ? null : _importScannedContents,
        ),
      ),
    );
    if (selected != null && valid && _pdf.isReady && selected != page) {
      await _pdf.goToPage(pageNumber: selected);
    }
  }

  Future<String> _loadPdfPageText(int page) async {
    if (!valid || !_pdf.isReady) throw const SourceException(SourceFailure.unavailable);
    final text = await _pdf.useDocument<PdfPageText>((document) => document.pages[page - 1].loadStructuredText());
    if (!valid) throw const SourceException(SourceFailure.unavailable);
    return text?.fullText.trim() ?? '';
  }

  Future<String?> _recognizePdfPage(int page) async {
    if (!valid || !_pdf.isReady) return null;
    final text = await _pdf.useDocument<String?>((document) async {
      final original = document.pages[page - 1];
      final scale = math.min(3.0, 2200 / math.max(original.width, original.height));
      final image = await original.render(fullWidth: original.width * scale, fullHeight: original.height * scale);
      if (image == null) return null;
      try {
        if (Platform.isIOS || Platform.isMacOS || Platform.isAndroid) {
          try {
            final recognized = await const MethodChannel('com.pleazyng/publication_ocr')
                .invokeMethod<String>('recognize', {
                  'pixels': image.pixels,
                  'width': image.width,
                  'height': image.height,
                  'language': widget.entry.language,
                })
                .timeout(const Duration(seconds: 25));
            if (recognized != null || !Platform.isMacOS) return recognized;
          } on Object {
            if (!Platform.isMacOS) return null;
          }
        }
        return await ScannedPublication.recognize(image.pixels, image.width, image.height);
      } finally {
        image.dispose();
      }
    });
    return valid ? text : null;
  }

  String get _scanContentsKey => 'scan-contents-v1:${widget.entry.key}:${widget.file.progressFingerprint}';

  Future<bool> _importScannedContents(String text, int offset) async {
    if (!valid || _previewOnly) return false;
    final items = [
      for (final article in scannedArticleLeads(text))
        if (article.page + offset >= 1 && article.page + offset <= _pages)
          {'title': article.title, 'page': article.page + offset, 'depth': 0},
    ];
    if (items.isEmpty) return false;
    await _sources!.repository.savePreference(_profile!, _scanContentsKey, {'items': items});
    if (!valid || !mounted) return false;
    setState(() => _toc = [..._authoredPdfToc, ...items]);
    return true;
  }

  Future<void> _preferences() async {
    await Navigator.push(
      context,
      MaterialPageRoute(
        builder: (_) => ReaderSettingsScreen(
          settings: _settings,
          fixed: _fixed,
          comic: _comic,
          onChanged: (value) async {
            if (!valid) return;
            _settings = normalizeReaderPreferences(value);
            if (!_previewOnly) await _sources!.repository.savePreference(_profile!, _preferenceKey, _settings);
            await _js('settings', readerSettings());
          },
        ),
      ),
    );
  }

  Future<void> _speak() async {
    if (_speaking) {
      await _stopSpeech();
      return;
    }
    String text;
    if (pdf) {
      text = await _loadPdfPageText(_pdf.pageNumber ?? 1);
    } else {
      text = (await _js('visibleText')) as String? ?? '';
    }
    if (!valid || !mounted) return;
    if (text.trim().isEmpty) {
      showSnackBar(context, t.messages.noResultsFound);
      return;
    }
    if (Platform.isLinux) {
      await _speakLinuxText(text);
      return;
    }
    _tts ??= FlutterTts();
    _tts!.setCompletionHandler(_onSpeechEnded);
    _tts!.setErrorHandler((_) => _onSpeechEnded());
    await _tts!.setSpeechRate(.5);
    if (widget.entry.language.isNotEmpty) await _tts!.setLanguage(widget.entry.language);
    if (!valid || !mounted) return;
    await _playback!.stop();
    await PlaybackCoordinator.instance.claimFiles(preserveWorkspaceVideo: true, preserveWorkspaceMusic: true);
    if (valid && mounted) {
      setState(() => _speaking = true);
      _syncReaderWorkspaceAudioCapability();
      final id = _workspaceSessionId;
      if (id != null) await _workspaceController?.setAudibleSession(id);
      await _tts!.speak(text);
    }
  }

  Future<void> _speakLinuxText(String text) async {
    final Process process;
    try {
      process = await Process.start('espeak-ng', ['--stdin']);
    } on ProcessException {
      if (mounted) showErrorSnackBar(context, t.fileSources.errorUnsupported);
      return;
    }
    _linuxSpeech = process;
    unawaited(process.stdout.drain<void>());
    unawaited(process.stderr.drain<void>());
    try {
      if (!mounted || !valid) return;
      await _playback!.stop();
      await PlaybackCoordinator.instance.claimFiles(preserveWorkspaceVideo: true, preserveWorkspaceMusic: true);
      if (!mounted || !valid || _linuxSpeech != process) return;
      setState(() => _speaking = true);
      _syncReaderWorkspaceAudioCapability();
      process.stdin.write(text);
      await process.stdin.close();
      await process.exitCode;
    } finally {
      process.kill();
      if (_linuxSpeech == process) {
        _linuxSpeech = null;
        _onSpeechEnded();
      }
    }
  }

  void _onSpeechEnded() {
    if (!mounted || !_speaking) return;
    setState(() => _speaking = false);
    _syncReaderWorkspaceAudioCapability();
  }

  Future<void> _stopSpeech() async {
    _linuxSpeech?.kill();
    await _tts?.stop();
    if (Platform.isLinux && valid && _server != null) {
      try {
        await _js('stopSpeech');
      } catch (_) {
        // best-effort: A closed browser has already stopped speech and retired its socket.
      }
    }
    if (mounted && !_disposed && _speaking) {
      setState(() => _speaking = false);
      _syncReaderWorkspaceAudioCapability();
    }
  }

  Future<void> _startReadAlong() async {
    if (_previewOnly) return;
    if (_readAlong) {
      await _playback!.pause();
      _playback!.removeListener(_followAudio);
      setState(() => _readAlong = false);
      _syncReaderWorkspaceAudioCapability();
      return;
    }
    await _stopSpeech();
    // Each authored clip is a separate slice, in spine order. Starting from
    // the current text does not write to the book's audiobook history.
    final section = _progress?.locator?.href.split('#').first;
    final activeIndex = section == null || section.isEmpty
        ? 0
        : _overlays.indexWhere((clip) => (clip['href'] as String).split('#').first == section);
    final queue = _overlays.skip(activeIndex < 0 ? 0 : activeIndex).toList();
    final files = <PublicationFile>[];
    final paths = <String, Uri>{};
    final hrefs = <String>[];
    for (final (index, clip) in queue.indexed) {
      final name = clip['audio'] as String;
      final begin = sourceInt(clip['beginMs']) ?? 0, end = sourceInt(clip['endMs']);
      final startFrame = (begin * 75 / 1000).round();
      final endFrame = end == null ? null : (end * 75 / 1000).round();
      if (endFrame != null && endFrame <= startFrame) continue;
      final file = PublicationFile(
        id: 'overlay:${widget.file.fingerprint}:$index',
        name: name,
        mimeType: 'audio/mp4',
        revision: widget.file.fingerprint,
        size: _server!.archive.files[name],
        durationMs: end == null ? null : end - begin,
        cueStart: startFrame,
        cueEnd: endFrame,
      );
      files.add(file);
      paths[file.id] = File(p.joinAll([_server!.archive.directory.path, ...name.split('/')])).uri;
      hrefs.add(clip['href'] as String);
    }
    if (files.isEmpty || !valid || !mounted) return;
    _playingOverlayHrefs = hrefs;
    _overlayHref = null;
    await _playback!.start(
      widget.entry,
      files,
      localOverrides: paths,
      persistProgress: false,
      isStartCurrent: () => valid && mounted,
    );
    if (!valid || !mounted) return;
    _playback!.addListener(_followAudio);
    setState(() => _readAlong = true);
    _syncReaderWorkspaceAudioCapability();
    final workspaceId = _workspaceSessionId;
    if (workspaceId != null) {
      await _workspaceController?.setAudibleSession(workspaceId);
      await _playback!.setWorkspaceAudioEnabled(true);
    }
    _followAudio();
  }

  void _followAudio() {
    final playback = _playback;
    if (!valid ||
        !_readAlong ||
        playback?.entry?.key != widget.entry.key ||
        playback?.files.firstOrNull?.id.startsWith('overlay:${widget.file.fingerprint}:') != true) {
      return;
    }
    final href = _playingOverlayHrefs.elementAtOrNull(playback!.fileIndex);
    if (href != null && href != _overlayHref) {
      _overlayHref = href;
      unawaited(_js('highlightHref', href));
    }
  }

  void _recordPdfView() {
    if (!valid || !_ready || !_pdf.isReady || _restoringPdf || _progress == null) return;
    final page = _pdf.pageNumber;
    if (page == null || page < 1 || page > _pages) return;
    final bounds = _pdf.layout.pageLayouts[page - 1];
    if (bounds.isEmpty || _pdf.viewSize.width <= 0) return;
    final center = _pdf.centerPosition;
    _progress = _progress!.copyWith(
      locator: ReadingLocator(
        href: '',
        page: page,
        viewX: ((center.dx - bounds.left) / bounds.width).clamp(0.0, 1.0),
        viewY: ((center.dy - bounds.top) / bounds.height).clamp(0.0, 1.0),
        viewScale: (_pdf.currentZoom * bounds.width / _pdf.viewSize.width).clamp(0.0, 32.0),
        fit: _pdfFit,
      ),
      fraction: page / _pages,
    );
    _scheduleSave();
  }

  Future<void> _restorePdfView(ReadingLocator? locator) async {
    if (!valid || locator == null || !_pdf.isReady || _restoringPdf) return;
    if (_pages == 0) return;
    final page = locator.page?.clamp(1, _pages).toInt();
    if (page == null) return;
    final bounds = _pdf.layout.pageLayouts[page - 1];
    if (bounds.isEmpty || locator.viewX == null || locator.viewY == null) return;
    _restoringPdf = true;
    _pdfFit = locator.fit;
    try {
      final position = Offset(bounds.left + bounds.width * locator.viewX!, bounds.top + bounds.height * locator.viewY!);
      final zoom = switch (locator.fit) {
        'fit-width' => (_pdf.viewSize.width - _pdf.params.margin * 2) / bounds.width,
        'fit-page' => _pdf.calcMatrixForFit(pageNumber: page)?.getMaxScaleOnAxis(),
        'actual' => 1.0,
        _ => locator.viewScale == null ? null : locator.viewScale! * _pdf.viewSize.width / bounds.width,
      };
      await _pdf.goTo(
        _pdf.calcMatrixFor(position, zoom: zoom?.clamp(_pdf.minScale, _pdf.maxScale).toDouble()),
        duration: Duration.zero,
      );
    } finally {
      _restoringPdf = false;
    }
  }

  Future<void> _pdfReady(PdfDocument document, PdfViewerController controller) async {
    if (!valid) return;
    _pages = document.pages.length;
    List<Map<String, dynamic>> flatten(List<PdfOutlineNode> nodes, int depth) => nodes
        .expand(
          (node) => [
            {'title': node.title, 'page': node.dest?.pageNumber ?? 1, 'depth': depth},
            ...flatten(node.children, depth + 1),
          ],
        )
        .toList();
    final outline = await document.loadOutline();
    final additions = !_previewOnly
        ? sourceList((await _sources!.repository.preference(_profile!, _scanContentsKey))['items'])
              .map(sourceMap)
              .where((item) {
                final page = sourceInt(item['page']);
                return page != null && page >= 1 && page <= _pages && item['title'] is String;
              })
              .take(100)
              .toList()
        : <Map<String, dynamic>>[];
    if (!valid || !mounted) return;
    await _restorePdfView(_progress?.locator);
    if (!valid || !mounted) return;
    _pdf.removeListener(_recordPdfView);
    _pdf.addListener(_recordPdfView);
    _authoredPdfToc = flatten(outline, 0);
    _markReaderReady(toc: [..._authoredPdfToc, ...additions]);
  }

  @override
  void dispose() {
    _loanExpiry?.cancel();
    _embeddedStartup?.cancel();
    _observedWorkspaceController?.unwatchRecovery(this);
    final workspaceSessionId = _workspaceSessionId;
    if (workspaceSessionId != null) {
      _workspaceController?.unregister(workspaceSessionId);
      _workspaceSessionId = null;
      _workspaceDetached = false;
    }
    final syncSources = _sources, syncKey = _heldProgressKey;
    if (syncSources != null && syncKey != null) {
      unawaited(
        _flush().then((_) => _writes.settled).whenComplete(() {
          syncSources.releaseProgress(syncKey);
          syncSources.scheduleSync();
        }),
      );
    }
    _disposed = true;
    unawaited(_releaseOfflineFileLease());
    WidgetsBinding.instance.removeObserver(this);
    _sources?.removeListener(_profileChanged);
    _observedWorkspaceController?.removeListener(_scheduleWorkspaceAutoJoin);
    _playback?.removeListener(_followAudio);
    PlaybackCoordinator.instance.unregisterNarrationSession(_stopSpeech);
    _saveTimer?.cancel();
    unawaited(_previewSession?.dispose());
    unawaited(_stopSpeech());
    _pdf.removeListener(_recordPdfView);
    _pdfSearch?.dispose();
    final session = _playback, server = _server;
    unawaited(() async {
      try {
        if (session?.entry?.key == widget.entry.key && session!.files.any((f) => f.id.startsWith('overlay:'))) {
          await session.stop();
        }
      } catch (_) {
        // best-effort: Native retirement failure must not retain a reader capability.
      } finally {
        await server?.close();
      }
    }());
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    if (_workspaceDetached) {
      return const Scaffold(
        backgroundColor: Colors.transparent,
        body: IgnorePointer(child: SizedBox.expand()),
      );
    }
    return _buildReaderSurface(context);
  }

  Widget _buildReaderSurface(BuildContext context) {
    final tv = PlatformDetector.isTVDevice();
    final compact = !tv && MediaQuery.sizeOf(context).width < 600 && !_externalLinuxReader && !_linuxEmbedded;
    final controlsHidden = _hideReaderControls && compact && _ready && _error == null;
    final quickFitWidth = compact && widget.entry.periodical != null && (pdf || _fixed);
    final body = _error != null
        ? Center(
            child: SingleChildScrollView(
              padding: const EdgeInsets.all(24),
              child: Column(
                mainAxisSize: MainAxisSize.min,
                children: [
                  SourceErrorMessage(message: sourceFailureText(_error!), textAlign: TextAlign.center),
                  if (_cloudConflict) ...[
                    const SizedBox(height: 12),
                    TextButton.icon(
                      onPressed: () async {
                        await Navigator.push(context, MaterialPageRoute(builder: (_) => const SourceSyncScreen()));
                        if (mounted) await _retryOpen();
                      },
                      icon: const AppIcon(Symbols.cloud_sync_rounded),
                      label: Text(t.audiobook.syncTitle),
                    ),
                  ],
                  const SizedBox(height: 12),
                  TextButton.icon(
                    onPressed: () => sourceAction(context, _retryOpen),
                    icon: const AppIcon(Symbols.refresh_rounded),
                    label: Text(t.common.retry),
                  ),
                  if (PlatformDetector.isTVDevice() && !_previewOnly && valid)
                    TextButton.icon(
                      onPressed: () => savePublicationForLater(context, widget.entry),
                      icon: const AppIcon(Symbols.bookmark_rounded),
                      label: Text(t.fileSources.keepForReading),
                    ),
                ],
              ),
            ),
          )
        : _loading
        ? Center(
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                CircularProgressIndicator(value: _transfer),
                const SizedBox(height: 16),
                Text(t.fileSources.loading),
              ],
            ),
          )
        : pdf
        ? PdfViewer.file(
            _file!.path,
            controller: _pdf,
            initialPageNumber: _progress?.locator?.page ?? 1,
            params: PdfViewerParams(
              backgroundColor: tokens(context).bg,
              forceEnableTextSemantics: true,
              onViewerReady: (document, controller) => unawaited(_pdfReady(document, controller)),
              pagePaintCallbacks: [if (_pdfSearch != null) _pdfSearch!.pageTextMatchPaintCallback],
              onPageChanged: (page) {
                if (!valid || page == null || !_ready) return;
                _recordPdfView();
                if (mounted) setState(() => _chapter = t.fileSources.page(number: formatCount(page)));
              },
              onViewSizeChanged: (_, previous, _) {
                if (previous == null || !_ready || _restoringPdf) return;
                final locator = _progress?.locator;
                WidgetsBinding.instance.addPostFrameCallback((_) {
                  if (mounted && valid) unawaited(_restorePdfView(locator));
                });
              },
              onInteractionStart: (_) => _pdfFit = null,
              customizeContextMenuItems: (params, items) {
                items.add(
                  ContextMenuButtonItem(
                    label: t.fileSources.note,
                    onPressed: () {
                      params.dismissContextMenu();
                      unawaited(
                        sourceAction(context, () async {
                          final quote = await params.textSelectionDelegate.getSelectedText();
                          if (mounted) await _addNote(quote: quote);
                        }),
                      );
                    },
                  ),
                );
              },
              linkHandlerParams: PdfLinkHandlerParams(
                onLinkTap: (link) async {
                  if (link.dest != null) {
                    await _pdf.goToDest(link.dest!);
                  } else if (mounted) {
                    showSnackBar(context, t.fileSources.externalBlocked);
                  }
                },
              ),
            ),
          )
        : _linuxEmbedded
        ? RommWebSurface(
            key: ValueKey(_url),
            url: _url!,
            partition: 'publication',
            permits: (uri) => uri.origin == _url?.origin,
            publication: true,
            nativeVisible: ModalRoute.isCurrentOf(context) != false,
            onError: _useLinuxBrowserFallback,
          )
        : Platform.isLinux
        ? Center(
            child: Padding(
              padding: const EdgeInsets.all(32),
              child: Column(
                mainAxisSize: MainAxisSize.min,
                children: [
                  SizedBox(width: 160, height: 240, child: SourceCover(entry: widget.entry)),
                  const SizedBox(height: 24),
                  Text(t.fileSources.browserReaderHelp, textAlign: TextAlign.center),
                  const SizedBox(height: 16),
                  FilledButton.icon(
                    onPressed: () => sourceAction(context, _launchBrowserReader),
                    icon: const AppIcon(Symbols.open_in_new_rounded),
                    label: Text(t.fileSources.browserReader),
                  ),
                ],
              ),
            ),
          )
        : InAppWebView(
            initialUrlRequest: URLRequest(url: WebUri(_url.toString())),
            initialSettings: InAppWebViewSettings(
              javaScriptEnabled: true,
              transparentBackground: true,
              disableContextMenu: false,
              javaScriptCanOpenWindowsAutomatically: false,
              supportMultipleWindows: false,
              allowFileAccess: false,
              allowContentAccess: false,
              javaScriptHandlersForMainFrameOnly: true,
              javaScriptBridgeForMainFrameOnly: true,
              javaScriptBridgeOriginAllowList: {'http://127.0.0.1:${_url!.port}'},
              useShouldOverrideUrlLoading: true,
              mediaPlaybackRequiresUserGesture: true,
            ),
            onWebViewCreated: (controller) {
              _web = controller;
              _sentReaderVisibility = null;
              controller.addJavaScriptHandler(
                handlerName: 'publication',
                callback: (arguments) async {
                  try {
                    await _bridge(arguments);
                  } catch (e) {
                    if (mounted && valid) setState(() => _error = e);
                  }
                  return null;
                },
              );
            },
            shouldOverrideUrlLoading: (_, action) async {
              final url = action.request.url?.toString() ?? '';
              if (url == _url.toString() || url.startsWith('blob:http://127.0.0.1:${_url!.port}/')) {
                return NavigationActionPolicy.ALLOW;
              }
              return NavigationActionPolicy.CANCEL;
            },
            onReceivedError: (_, request, error) {
              if (request.isForMainFrame == true && mounted) {
                setState(() => _error = const SourceException(SourceFailure.unavailable));
              }
            },
            onPermissionRequest: (_, request) async =>
                PermissionResponse(resources: request.resources, action: PermissionResponseAction.DENY),
          );
    return Scaffold(
      appBar: controlsHidden
          ? null
          : AppBar(
              title: Text(isolateDisplayText(_readerTitle), maxLines: 1, overflow: TextOverflow.ellipsis),
              actions: [
                if (!_previewOnly && !compact && !_linuxEmbedded)
                  FocusableButton(
                    autoScroll: false,
                    onPressed: _ready ? _toggleReaderWorkspace : null,
                    child: IconButton(
                      tooltip: _workspaceDetached ? t.common.returnToFullView : t.videoControls.openMiniPlayer,
                      onPressed: _ready ? _toggleReaderWorkspace : null,
                      icon: const AppIcon(Symbols.picture_in_picture_alt_rounded),
                    ),
                  ),
                IconButton(
                  tooltip: _comic ? t.comics.thumbnails : t.fileSources.contents,
                  onPressed: _ready ? () => sourceAction(context, _contents) : null,
                  icon: const AppIcon(Symbols.format_list_bulleted_rounded),
                ),
                if (quickFitWidth)
                  IconButton(
                    tooltip: t.fileSources.fitWidth,
                    onPressed: _ready ? () => sourceAction(context, () => _zoom('fit-width')) : null,
                    icon: const AppIcon(Symbols.width_rounded),
                  ),
                if (!_comic && !compact)
                  IconButton(
                    tooltip: t.fileSources.searchBook,
                    onPressed: _ready ? () => sourceAction(context, _search) : null,
                    icon: const AppIcon(Symbols.search_rounded),
                  ),
                AppMenuButton<String>(
                  icon: const AppIcon(Symbols.more_vert_rounded),
                  tooltip: t.fileSources.preferences,
                  adaptiveSheet: true,
                  enabled: _ready,
                  entriesBuilder: (_) => [
                    if (compact)
                      AppMenuItem(
                        value: 'fullscreen',
                        label: t.fileSources.fullscreen,
                        icon: Symbols.fullscreen_rounded,
                      ),
                    if (compact && !_comic)
                      AppMenuItem(value: 'search', label: t.fileSources.searchBook, icon: Symbols.search_rounded),
                    if (compact && !_previewOnly)
                      AppMenuItem(
                        value: 'workspace',
                        label: _workspaceDetached ? t.common.returnToFullView : t.videoControls.openMiniPlayer,
                        icon: Symbols.picture_in_picture_alt_rounded,
                      ),
                    if (pdf)
                      AppMenuItem(value: 'page-text', label: t.fileSources.pageText, icon: Symbols.subject_rounded),
                    if (!_previewOnly)
                      AppMenuItem(
                        value: 'note',
                        label: _selectedCFI == null ? t.fileSources.bookmark : t.fileSources.highlight,
                        icon: Symbols.bookmark_add_rounded,
                      ),
                    if (!_previewOnly)
                      AppMenuItem(value: 'notes', label: t.fileSources.bookmarks, icon: Symbols.bookmarks_rounded),
                    AppMenuItem(
                      value: 'jump',
                      label: pdf || _fixed ? t.fileSources.goToPage : t.fileSources.goToSection,
                      icon: Symbols.numbers_rounded,
                    ),
                    if (_comic &&
                        _settings['comicMode'] != 'webtoon' &&
                        _settings['splitWide'] != true &&
                        _settings['spread'] != 'single')
                      for (final page in _spreadPages)
                        AppMenuItem(
                          value: 'solo:$page',
                          label:
                              '${(_settings['soloPages'] as List).contains(page) ? t.viewing.pairPage : t.viewing.soloPage} · ${page + 1}',
                          icon: Symbols.menu_book_rounded,
                        ),
                    if (pdf || _fixed) ...[
                      AppMenuItem(value: 'fit-page', label: t.fileSources.fitPage, icon: Symbols.fit_screen_rounded),
                      AppMenuItem(value: 'fit-width', label: t.fileSources.fitWidth, icon: Symbols.width_rounded),
                      if (_comic)
                        AppMenuItem(value: 'fit-height', label: t.comics.fitHeight, icon: Symbols.height_rounded),
                      AppMenuItem(value: 'actual', label: t.fileSources.actualSize, icon: Symbols.zoom_in_rounded),
                    ],
                    if (!pdf)
                      AppMenuItem(
                        value: 'settings',
                        label: t.fileSources.readerSettings,
                        icon: Symbols.text_fields_rounded,
                      ),
                    if ((pdf || !_externalLinuxReader) && (!_comic || _comicText))
                      AppMenuItem(
                        value: 'tts',
                        label: _speaking ? t.fileSources.stopReading : t.fileSources.readAloud,
                        icon: Symbols.record_voice_over_rounded,
                      ),
                    if (!_previewOnly && _overlays.isNotEmpty)
                      AppMenuItem(
                        value: 'along',
                        label: _readAlong ? t.fileSources.pause : t.fileSources.readAlong,
                        icon: Symbols.headphones_rounded,
                      ),
                    if (!_previewOnly)
                      AppMenuItem(value: 'finished', label: t.fileSources.markFinished, icon: Symbols.done_rounded),
                  ],
                  onSelected: (action) => sourceAction(context, () async {
                    if (action.startsWith('solo:')) {
                      final page = int.parse(action.substring(5));
                      final pages = (_settings['soloPages'] as List).whereType<int>().toSet();
                      if (!pages.remove(page)) pages.add(page);
                      _settings = normalizeReaderPreferences({..._settings, 'soloPages': pages.toList()});
                      if (!_previewOnly) {
                        await _sources!.repository.savePreference(_profile!, _preferenceKey, _settings);
                      }
                      await _js('settings', readerSettings());
                      return;
                    }
                    switch (action) {
                      case 'fullscreen':
                        if (mounted) setState(() => _hideReaderControls = true);
                      case 'search':
                        await _search();
                      case 'workspace':
                        _toggleReaderWorkspace();
                      case 'page-text':
                        await _openPdfText();
                      case 'jump':
                        await _jumpToPage();
                      case 'fit-page':
                      case 'fit-width':
                      case 'fit-height':
                      case 'actual':
                        await _zoom(action == 'actual' && !pdf ? 'actual' : action);
                      case 'note':
                        await _addNote();
                      case 'notes':
                        await _notes();
                      case 'settings':
                        await _preferences();
                      case 'tts':
                        await _speak();
                      case 'along':
                        await _startReadAlong();
                      case 'finished':
                        if (_finishing || !valid) return;
                        _finishing = true;
                        try {
                          final saved = await _flush(finish: true);
                          if (saved && context.mounted && valid) Navigator.pop(context);
                        } finally {
                          _finishing = false;
                        }
                    }
                  }),
                ),
              ],
            ),
      body: CallbackShortcuts(
        bindings: {
          const SingleActivator(LogicalKeyboardKey.equal, control: true): () =>
              unawaited(sourceAction(context, () => _zoom('in'))),
          const SingleActivator(LogicalKeyboardKey.minus, control: true): () =>
              unawaited(sourceAction(context, () => _zoom('out'))),
          const SingleActivator(LogicalKeyboardKey.digit0, control: true): () =>
              unawaited(sourceAction(context, () => _zoom('fit-page'))),
          const SingleActivator(LogicalKeyboardKey.equal, control: true, shift: true): () =>
              unawaited(sourceAction(context, () => _zoom('in'))),
          const SingleActivator(LogicalKeyboardKey.equal, meta: true): () =>
              unawaited(sourceAction(context, () => _zoom('in'))),
          const SingleActivator(LogicalKeyboardKey.equal, meta: true, shift: true): () =>
              unawaited(sourceAction(context, () => _zoom('in'))),
          const SingleActivator(LogicalKeyboardKey.minus, meta: true): () =>
              unawaited(sourceAction(context, () => _zoom('out'))),
          const SingleActivator(LogicalKeyboardKey.digit0, meta: true): () =>
              unawaited(sourceAction(context, () => _zoom('fit-page'))),
        },
        child: SafeArea(
          child: Stack(
            fit: StackFit.expand,
            children: [
              _readerViewport(
                _ReaderSurfaceVisibility(
                  onChanged: _observeReaderSurface,
                  onDisposed: _releaseReaderSurface,
                  child: body,
                ),
              ),
              if (controlsHidden)
                PositionedDirectional(
                  end: 12,
                  bottom: 12,
                  child: IconButton.filledTonal(
                    autofocus: true,
                    tooltip: t.fileSources.showReaderControls,
                    onPressed: () => setState(() => _hideReaderControls = false),
                    icon: const AppIcon(Symbols.fullscreen_exit_rounded),
                  ),
                ),
            ],
          ),
        ),
      ),
      bottomNavigationBar: controlsHidden
          ? null
          : SafeArea(
              top: false,
              child: Padding(
                padding: const EdgeInsets.symmetric(horizontal: 12),
                child: Row(
                  children: [
                    IconButton(
                      tooltip: t.fileSources.previousPage,
                      onPressed: _ready ? () => sourceAction(context, () => _navigate(false)) : null,
                      icon: AppIcon(_readerRtl ? Symbols.chevron_right_rounded : Symbols.chevron_left_rounded),
                    ),
                    Expanded(
                      child: Text(
                        isolateDisplayText(
                          [
                            _chapter,
                            if (_progress != null) formatPercent(_progress!.fraction),
                          ].where((part) => part.isNotEmpty).join(' · '),
                        ),
                        maxLines: 2,
                        overflow: TextOverflow.ellipsis,
                        textAlign: TextAlign.center,
                      ),
                    ),
                    IconButton(
                      tooltip: t.fileSources.zoomOut,
                      onPressed: _ready ? () => sourceAction(context, () => _zoom('out')) : null,
                      icon: const AppIcon(Symbols.zoom_out_rounded),
                    ),
                    IconButton(
                      tooltip:
                          '${t.fileSources.zoomIn}${_viewZoom is num ? ' (${formatPercent(_viewZoom as num)})' : ''}',
                      onPressed: _ready ? () => sourceAction(context, () => _zoom('in')) : null,
                      icon: const AppIcon(Symbols.zoom_in_rounded),
                    ),
                    IconButton(
                      tooltip: t.fileSources.nextPage,
                      autofocus: tv,
                      onPressed: _ready ? () => sourceAction(context, () => _navigate(true)) : null,
                      icon: AppIcon(_readerRtl ? Symbols.chevron_left_rounded : Symbols.chevron_right_rounded),
                    ),
                  ],
                ),
              ),
            ),
    );
  }
}

/// Reports whether a retained route or workspace surface can actually render.
/// It leaves the WebView/reader state mounted while its bitmap owners suspend.
class _ReaderSurfaceVisibility extends StatefulWidget {
  const _ReaderSurfaceVisibility({required this.onChanged, required this.onDisposed, required this.child});

  final void Function(Object owner, bool visible) onChanged;
  final void Function(Object owner) onDisposed;
  final Widget child;

  @override
  State<_ReaderSurfaceVisibility> createState() => _ReaderSurfaceVisibilityState();
}

class _ReaderSurfaceVisibilityState extends State<_ReaderSurfaceVisibility> {
  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    widget.onChanged(this, TickerMode.valuesOf(context).enabled);
  }

  @override
  void didUpdateWidget(covariant _ReaderSurfaceVisibility oldWidget) {
    super.didUpdateWidget(oldWidget);
    widget.onChanged(this, TickerMode.valuesOf(context).enabled);
  }

  @override
  void dispose() {
    widget.onDisposed(this);
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => widget.child;
}

class _ReaderContents extends StatelessWidget {
  const _ReaderContents({required this.items, this.comic = false, this.origin, this.document, this.currentPage = 1});
  final List<Map<String, dynamic>> items;
  final bool comic;
  final Uri? origin;
  final PdfDocument? document;
  final int currentPage;
  @override
  Widget build(BuildContext context) => FocusedScrollScaffold(
    title: Text(comic ? t.comics.thumbnails : t.fileSources.contents),
    slivers: [
      if (document case final pdf?)
        SliverPadding(
          padding: const EdgeInsets.all(24),
          sliver: SliverGrid.builder(
            gridDelegate: const SliverGridDelegateWithMaxCrossAxisExtent(
              maxCrossAxisExtent: 168,
              childAspectRatio: .68,
              crossAxisSpacing: 12,
              mainAxisSpacing: 12,
            ),
            itemCount: pdf.pages.length,
            itemBuilder: (context, index) {
              final page = index + 1;
              void open() => Navigator.pop(context, <String, dynamic>{'page': page});
              return Semantics(
                selected: page == currentPage,
                label: t.fileSources.page(number: page),
                button: true,
                child: FocusableWrapper(
                  onSelect: open,
                  child: InkWell(
                    onTap: open,
                    canRequestFocus: false,
                    child: Column(
                      children: [
                        Expanded(
                          child: ExcludeSemantics(
                            child: PdfPageView(document: pdf, pageNumber: page, maximumDpi: 72),
                          ),
                        ),
                        Text(t.fileSources.page(number: page), maxLines: 1, overflow: TextOverflow.ellipsis),
                      ],
                    ),
                  ),
                ),
              );
            },
          ),
        ),
      if (items.isNotEmpty)
        SliverPadding(
          padding: const EdgeInsets.all(24),
          sliver: comic && origin != null
              ? SliverGrid.builder(
                  gridDelegate: SliverGridDelegateWithMaxCrossAxisExtent(
                    maxCrossAxisExtent: 220,
                    mainAxisExtent: 200 + MediaQuery.textScalerOf(context).scale(60),
                    mainAxisSpacing: 12,
                    crossAxisSpacing: 12,
                  ),
                  itemCount: items.length,
                  itemBuilder: (context, i) {
                    final selected = i + 1 == currentPage;
                    final radius = tokens(context).radiusMd;
                    final theme = Theme.of(context);
                    return Semantics(
                      selected: selected,
                      child: FocusableWrapper(
                        disableScale: true,
                        borderRadius: radius,
                        onSelect: () => Navigator.pop(context, items[i]),
                        child: Material(
                          color: theme.colorScheme.surfaceContainerHighest,
                          borderRadius: BorderRadius.circular(radius),
                          clipBehavior: Clip.antiAlias,
                          child: InkWell(
                            canRequestFocus: false,
                            onTap: () => Navigator.pop(context, items[i]),
                            child: DecoratedBox(
                              decoration: BoxDecoration(
                                color: selected ? theme.colorScheme.primary.withValues(alpha: 0.12) : null,
                                borderRadius: BorderRadius.circular(radius),
                              ),
                              child: Column(
                                children: [
                                  Expanded(
                                    child: VisibilityAwareImage(
                                      builder: (context) => Image.network(
                                        origin!
                                            .resolve('book/${Uri.encodeComponent('${items[i]['href']}')}?thumbnail=1')
                                            .toString(),
                                        cacheWidth: 240,
                                        excludeFromSemantics: true,
                                        fit: BoxFit.contain,
                                        errorBuilder: (_, _, _) => const AppIcon(Symbols.image_not_supported_rounded),
                                      ),
                                    ),
                                  ),
                                  Padding(
                                    padding: const EdgeInsets.all(8),
                                    child: Text(
                                      t.fileSources.page(number: i + 1),
                                      maxLines: 2,
                                      overflow: TextOverflow.ellipsis,
                                    ),
                                  ),
                                ],
                              ),
                            ),
                          ),
                        ),
                      ),
                    );
                  },
                )
              : SliverList.builder(
                  itemCount: items.length,
                  itemBuilder: (context, i) => Padding(
                    padding: EdgeInsetsDirectional.only(start: (sourceInt(items[i]['depth']) ?? 0).clamp(0, 5) * 16.0),
                    child: SourceTile(
                      title: items[i]['title'] as String? ?? '',
                      index: i,
                      count: items.length,
                      onTap: () => Navigator.pop(context, items[i]),
                      icon: Symbols.menu_book_rounded,
                    ),
                  ),
                ),
        ),
    ],
  );
}

class _BookSearchScreen extends StatefulWidget {
  const _BookSearchScreen({required this.search});
  final Future<List<Map<String, dynamic>>> Function(String) search;
  @override
  State<_BookSearchScreen> createState() => _BookSearchScreenState();
}

class _BookSearchScreenState extends State<_BookSearchScreen> {
  final _query = TextEditingController();
  List<Map<String, dynamic>> _results = [];
  bool _searching = false;
  int _epoch = 0;

  Future<void> _search(String query) async {
    final epoch = ++_epoch;
    setState(() => _searching = true);
    try {
      final result = await widget.search(query);
      if (mounted && epoch == _epoch) setState(() => _results = result);
    } finally {
      if (mounted && epoch == _epoch) setState(() => _searching = false);
    }
  }

  @override
  void dispose() {
    _query.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => FocusedScrollScaffold(
    title: Text(t.fileSources.searchBook),
    slivers: [
      SliverPadding(
        padding: const EdgeInsets.all(24),
        sliver: SliverToBoxAdapter(
          child: Column(
            children: [
              FocusableTextField(
                controller: _query,
                autofocus: true,
                onSubmitted: (q) => sourceAction(context, () => _search(q)),
                textInputAction: TextInputAction.search,
                decoration: InputDecoration(
                  labelText: t.fileSources.searchBook,
                  suffixIcon: const AppIcon(Symbols.search_rounded),
                ),
              ),
              if (_searching) const LinearProgressIndicator(),
              if (!_searching && _results.isEmpty)
                Padding(padding: const EdgeInsets.all(24), child: Text(t.fileSources.noMatches)),
            ],
          ),
        ),
      ),
      SliverPadding(
        padding: const EdgeInsets.symmetric(horizontal: 24),
        sliver: SliverList.builder(
          itemCount: _results.length,
          itemBuilder: (context, i) => SourceTile(
            title: _results[i]['text'] as String? ?? '',
            index: i,
            count: _results.length,
            onTap: () => Navigator.pop(context, _results[i]['cfi']),
          ),
        ),
      ),
    ],
  );
}

class _PdfPageTextScreen extends StatefulWidget {
  const _PdfPageTextScreen({
    required this.initialPage,
    required this.pageCount,
    required this.loadPage,
    this.recognizePage,
    this.importContents,
  });

  final int initialPage, pageCount;
  final Future<String> Function(int) loadPage;
  final Future<String?> Function(int)? recognizePage;
  final Future<bool> Function(String, int)? importContents;

  @override
  State<_PdfPageTextScreen> createState() => _PdfPageTextScreenState();
}

class _PdfPageTextScreenState extends State<_PdfPageTextScreen> {
  final _offsetInput = TextEditingController();
  late int _page = widget.initialPage;
  late Future<String> _text = widget.loadPage(_page);
  bool _requestedOcr = false;

  void _changePage(int page) => setState(() {
    _page = page;
    _text = widget.loadPage(page);
    _requestedOcr = false;
  });

  void _recognize() => setState(() {
    _requestedOcr = true;
    _text = widget.recognizePage!(_page).then((result) {
      if (result == null) throw const SourceException(SourceFailure.unavailable);
      return result;
    });
  });

  @override
  void dispose() {
    _offsetInput.dispose();
    super.dispose();
  }

  Future<void> _addContents(String text) async {
    _offsetInput.clear();
    final offset = await showScopedDialog<int>(
      context: context,
      builder: (_) {
        var value = 0;
        return AlertDialog(
          title: Text(t.fileSources.importArticleLinks),
          content: FocusableTextField(
            controller: _offsetInput,
            autofocus: true,
            keyboardType: const TextInputType.numberWithOptions(signed: true),
            decoration: InputDecoration(
              labelText: t.fileSources.printedPageOffset,
              helperText: t.fileSources.printedPageOffsetHelp,
              helperMaxLines: 3,
              hintText: '0',
            ),
            onChanged: (text) => value = parseLocalizedInteger(text) ?? 0,
          ),
          actions: [
            DialogActionButton(onPressed: () => Navigator.pop(context), label: t.common.cancel),
            DialogActionButton(onPressed: () => Navigator.pop(context, value), label: t.common.save, isPrimary: true),
          ],
        );
      },
    );
    if (offset == null || !mounted) return;
    await sourceAction(context, () async {
      final saved = await widget.importContents!(text, offset);
      if (mounted) showSnackBar(context, saved ? t.fileSources.articleLinksSaved : t.fileSources.noMatches);
    });
  }

  @override
  Widget build(BuildContext context) => Scaffold(
    appBar: AppBar(
      title: Text(t.fileSources.pageText),
      actions: [
        IconButton(
          onPressed: () => Navigator.pop(context, _page),
          tooltip: t.fileSources.goToPage,
          icon: const AppIcon(Symbols.picture_as_pdf_rounded),
        ),
      ],
    ),
    body: FutureBuilder<String>(
      key: ValueKey(_page),
      future: _text,
      builder: (context, snapshot) {
        if (snapshot.connectionState == ConnectionState.waiting) {
          return const Center(child: CircularProgressIndicator());
        }
        if (snapshot.hasError) {
          return Center(
            child: Padding(
              padding: const EdgeInsets.all(24),
              child: Column(
                mainAxisSize: MainAxisSize.min,
                children: [
                  if (_requestedOcr)
                    Text(
                      Platform.isLinux || Platform.isWindows
                          ? t.fileSources.scanRecognitionUnavailable
                          : t.fileSources.errorUnavailable,
                      textAlign: TextAlign.center,
                    ),
                  TextButton(onPressed: () => _changePage(_page), child: Text(t.common.retry)),
                ],
              ),
            ),
          );
        }
        final text = snapshot.data ?? '';
        return SingleChildScrollView(
          padding: const EdgeInsets.all(24),
          child: Center(
            child: ConstrainedBox(
              constraints: const BoxConstraints(maxWidth: 680),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  if (text.isEmpty) Text(t.fileSources.pageTextUnavailable),
                  if (text.isEmpty && !_requestedOcr && widget.recognizePage != null)
                    TextButton(onPressed: _recognize, child: Text(t.fileSources.recognizeScannedPage)),
                  if (text.isNotEmpty) SelectableText(text, style: Theme.of(context).textTheme.bodyLarge),
                  if (widget.importContents != null && scannedArticleLeads(text).isNotEmpty)
                    TextButton(onPressed: () => _addContents(text), child: Text(t.fileSources.importArticleLinks)),
                ],
              ),
            ),
          ),
        );
      },
    ),
    bottomNavigationBar: SafeArea(
      top: false,
      child: Row(
        mainAxisAlignment: MainAxisAlignment.center,
        children: [
          IconButton(
            tooltip: t.fileSources.previousPage,
            onPressed: _page > 1 ? () => _changePage(_page - 1) : null,
            icon: AppIcon(
              Directionality.of(context) == TextDirection.rtl
                  ? Symbols.chevron_right_rounded
                  : Symbols.chevron_left_rounded,
            ),
          ),
          Flexible(
            child: Text(t.fileSources.page(number: formatCount(_page)), maxLines: 2, textAlign: TextAlign.center),
          ),
          IconButton(
            tooltip: t.fileSources.nextPage,
            onPressed: _page < widget.pageCount ? () => _changePage(_page + 1) : null,
            icon: AppIcon(
              Directionality.of(context) == TextDirection.rtl
                  ? Symbols.chevron_left_rounded
                  : Symbols.chevron_right_rounded,
            ),
          ),
        ],
      ),
    ),
  );
}

class _PdfSearchScreen extends StatefulWidget {
  const _PdfSearchScreen({required this.search});
  final PdfTextSearcher search;
  @override
  State<_PdfSearchScreen> createState() => _PdfSearchScreenState();
}

class _PdfSearchScreenState extends State<_PdfSearchScreen> {
  final _query = TextEditingController();

  @override
  void initState() {
    super.initState();
    widget.search.addListener(_changed);
  }

  void _changed() {
    if (mounted) setState(() {});
  }

  @override
  void dispose() {
    widget.search.removeListener(_changed);
    _query.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => FocusedScrollScaffold(
    title: Text(t.fileSources.searchBook),
    slivers: [
      SliverPadding(
        padding: const EdgeInsets.all(24),
        sliver: SliverToBoxAdapter(
          child: Column(
            children: [
              FocusableTextField(
                controller: _query,
                autofocus: true,
                onChanged: (query) => widget.search.startTextSearch(query.trim(), goToFirstMatch: false),
                textInputAction: TextInputAction.search,
                decoration: InputDecoration(labelText: t.fileSources.searchBook),
              ),
              if (widget.search.isSearching) const LinearProgressIndicator(),
              if (!widget.search.isSearching && _query.text.trim().isNotEmpty && widget.search.matches.isEmpty)
                Padding(padding: const EdgeInsets.only(top: 16), child: Text(t.fileSources.noPdfMatches)),
              for (var i = 0; i < widget.search.matches.length; i++)
                SourceTile(
                  title: t.fileSources.page(number: formatCount(widget.search.matches[i].pageNumber)),
                  onTap: () async {
                    await widget.search.goToMatchOfIndex(i);
                    if (context.mounted) Navigator.pop(context);
                  },
                ),
            ],
          ),
        ),
      ),
    ],
  );
}

class ReaderSettingsScreen extends StatefulWidget {
  const ReaderSettingsScreen({
    super.key,
    required this.settings,
    required this.onChanged,
    this.fixed = false,
    this.comic = false,
  });
  final bool fixed, comic;
  final Map<String, dynamic> settings;
  final Future<void> Function(Map<String, dynamic>) onChanged;
  @override
  State<ReaderSettingsScreen> createState() => _ReaderSettingsScreenState();
}

class _ReaderSettingsScreenState extends State<ReaderSettingsScreen> {
  late Map<String, dynamic> value = normalizeReaderPreferences(widget.settings);
  void set(String key, Object v) {
    setState(() => value[key] = v);
    unawaited(sourceAction(context, () => widget.onChanged({...value})));
  }

  @override
  Widget build(BuildContext context) => FocusedScrollScaffold(
    title: Text(t.fileSources.readerSettings),
    slivers: [
      SliverPadding(
        padding: const EdgeInsets.all(24),
        sliver: SliverToBoxAdapter(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(
                widget.comic
                    ? '${t.fileSources.readerControlsHelp}\n\n${t.comics.controlsHelp}'
                    : t.fileSources.readerControlsHelp,
              ),
              if (widget.comic) Text(t.comics.savedForComic),
              const SizedBox(height: 24),
              if (widget.comic) ...[
                DropdownButtonFormField<String>(
                  key: ValueKey('comicMode:${value['comicMode']}'),
                  isExpanded: true,
                  initialValue: value['comicMode'] as String,
                  decoration: InputDecoration(labelText: t.comics.readingMode),
                  items: [
                    DropdownMenuItem(value: 'panels', child: Text(t.viewing.guidedPanels)),
                    DropdownMenuItem(value: 'paged', child: Text(t.comics.paged)),
                    DropdownMenuItem(value: 'webtoon', child: Text(t.comics.webtoon)),
                  ],
                  onChanged: (v) {
                    if (v != null) set('comicMode', v);
                  },
                ),
                SwitchListTile(
                  contentPadding: EdgeInsets.zero,
                  title: Text(t.comics.coverAlone),
                  value: value['coverAlone'] == true,
                  onChanged: value['comicMode'] == 'webtoon' ? null : (v) => set('coverAlone', v),
                ),
                SwitchListTile(
                  contentPadding: EdgeInsets.zero,
                  title: Text(t.comics.splitWide),
                  subtitle: Text(t.comics.splitWideHelp),
                  value: value['splitWide'] == true,
                  onChanged: value['comicMode'] == 'webtoon' ? null : (v) => set('splitWide', v),
                ),
                const SizedBox(height: 24),
              ],
              if (widget.fixed)
                for (final option in [
                  (
                    'spread',
                    t.fileSources.pageLayout,
                    {
                      'auto': t.fileSources.automatic,
                      'single': t.fileSources.singlePage,
                      'double': t.fileSources.twoPages,
                    },
                  ),
                  (
                    'direction',
                    t.fileSources.readingDirection,
                    {
                      'auto': t.fileSources.automatic,
                      'ltr': t.fileSources.leftToRight,
                      'rtl': t.fileSources.rightToLeft,
                    },
                  ),
                ]) ...[
                  DropdownButtonFormField<String>(
                    key: ValueKey('${option.$1}:${value[option.$1]}'),
                    isExpanded: true,
                    initialValue: value[option.$1] as String? ?? 'auto',
                    decoration: InputDecoration(labelText: option.$2),
                    items: [
                      for (final entry in option.$3.entries)
                        DropdownMenuItem(value: entry.key, child: Text(entry.value)),
                    ],
                    onChanged:
                        widget.comic &&
                            option.$1 == 'spread' &&
                            (value['comicMode'] == 'webtoon' || value['splitWide'] == true)
                        ? null
                        : (v) {
                            if (v != null) set(option.$1, v);
                          },
                  ),
                  const SizedBox(height: 24),
                ],
              Text(t.fileSources.readerTheme),
              const SizedBox(height: 12),
              Wrap(
                spacing: 8,
                children: [
                  for (final choice in {
                    'app': t.fileSources.appTheme,
                    'paper': t.fileSources.paper,
                    'sepia': t.fileSources.sepia,
                    'night': t.fileSources.night,
                  }.entries)
                    ChoiceChip(
                      label: Text(choice.value),
                      selected: (value['theme'] ?? 'app') == choice.key,
                      onSelected: (_) => set('theme', choice.key),
                    ),
                ],
              ),
              const SizedBox(height: 24),
              if (!widget.fixed) ...[
                DropdownButtonFormField<String>(
                  isExpanded: true,
                  key: ValueKey(value['font']),
                  initialValue: value['font'] as String? ?? 'serif',
                  decoration: InputDecoration(labelText: t.fileSources.font),
                  items: [
                    for (final entry in {
                      'serif': t.fileSources.serif,
                      'sans': t.fileSources.sans,
                      'mono': t.fileSources.mono,
                    }.entries)
                      DropdownMenuItem(value: entry.key, child: Text(entry.value)),
                  ],
                  onChanged: (v) {
                    if (v != null) set('font', v);
                  },
                ),
                for (final row in [
                  ('fontSize', t.fileSources.fontSize, 12.0, 72.0, 20.0),
                  ('letterSpacing', t.fileSources.letterSpacing, 0.0, .3, 0.0),
                  ('wordSpacing', t.fileSources.wordSpacing, 0.0, .5, 0.0),
                  ('lineHeight', t.fileSources.lineHeight, 1.0, 2.5, 1.6),
                  ('margin', t.fileSources.margin, 2.0, 20.0, 8.0),
                ]) ...[
                  const SizedBox(height: 24),
                  Text(row.$2),
                  FocusableSlider(
                    min: row.$3,
                    max: row.$4,
                    value: ((value[row.$1] as num?)?.toDouble() ?? row.$5).clamp(row.$3, row.$4),
                    semanticLabel: row.$2,
                    semanticFormatterCallback: (v) =>
                        '${row.$2}: ${formatDecimal(v, maximumDecimals: row.$1 == 'fontSize' ? 0 : 2)}',
                    onChanged: (v) => setState(() => value[row.$1] = v),
                    onChangeEnd: (v) => set(row.$1, v),
                  ),
                ],
                SwitchListTile(
                  contentPadding: EdgeInsets.zero,
                  title: Text(t.fileSources.scroll),
                  value: value['scrolled'] == true,
                  onChanged: (v) => set('scrolled', v),
                ),
                SwitchListTile(
                  contentPadding: EdgeInsets.zero,
                  title: Text(t.fileSources.justify),
                  value: value['justify'] == true,
                  onChanged: (v) => set('justify', v),
                ),
                ListTile(
                  contentPadding: EdgeInsets.zero,
                  title: Text(t.fileSources.columns),
                  trailing: DropdownButton<int>(
                    value: sourceInt(value['columns']) ?? 2,
                    items: [
                      for (final n in [1, 2]) DropdownMenuItem(value: n, child: Text('$n')),
                    ],
                    onChanged: (v) {
                      if (v != null) set('columns', v);
                    },
                  ),
                ),
              ],
              const SizedBox(height: 24),
              TextButton.icon(
                onPressed: () {
                  setState(() => value = normalizeReaderPreferences({}));
                  unawaited(sourceAction(context, () => widget.onChanged({...value})));
                },
                icon: const AppIcon(Symbols.restart_alt_rounded),
                label: Text(t.fileSources.resetReader),
              ),
            ],
          ),
        ),
      ),
    ],
  );
}

import '../../widgets/app_icon.dart';
import 'package:material_symbols_icons/symbols.dart';
import 'package:flutter/material.dart';
import 'package:provider/provider.dart';

import '../../i18n/strings.g.dart';
import '../../focus/focusable_text_field.dart';
import 'source_video_navigation.dart';
import '../../services/subtitle_retimer.dart';
import '../../sources/adapters/podcast_rss_source.dart';
import '../../sources/podcast_transcript.dart';
import '../../sources/source_controller.dart';
import '../../sources/source_models.dart';
import '../../sources/source_playback.dart';
import '../../utils/platform_detector.dart';
import '../../widgets/focusable_list_tile.dart';
import '../../widgets/fold_regions.dart';
import '../../widgets/focused_scroll_scaffold.dart';
import 'source_widgets.dart';

class PodcastTranscriptScreen extends StatefulWidget {
  const PodcastTranscriptScreen({super.key, required this.entry});
  final SourceEntry entry;
  @override
  State<PodcastTranscriptScreen> createState() => _PodcastTranscriptScreenState();
}

class _PodcastTranscriptScreenState extends State<PodcastTranscriptScreen> {
  final _search = TextEditingController();
  PodcastTranscript? _transcript;
  List<SubtitleCue> _visible = const [];
  List<RegExpMatch> _matches = const [];
  int _selected = 0;
  SourceController? _owner;
  int? _epoch;
  String _query = '';
  bool _loading = true;
  Object? _error;

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    final owner = context.watch<SourceController>();
    if (!identical(owner, _owner) || _epoch != owner.generation) {
      _owner = owner;
      _epoch = owner.generation;
      _transcript = null;
      _visible = const [];
      _loading = true;
      _error = null;
      _load();
    }
  }

  void _filter() {
    _visible = (_transcript?.cues ?? const <SubtitleCue>[])
        .where((cue) => _query.isEmpty || cue.text.toLowerCase().contains(_query.toLowerCase()))
        .toList();
    _selected = 0;
    _matches = _query.isEmpty || _transcript?.cues.isNotEmpty != false
        ? const []
        : RegExp(RegExp.escape(_query), caseSensitive: false).allMatches(_transcript!.text).take(1000).toList();
  }

  Future<void> _load({bool refresh = false}) async {
    final owner = _owner!, epoch = owner.generation;
    final key = 'podcast-transcript-v1:${sourceDigest(widget.entry.key)}';
    try {
      await owner.ready;
      owner.requireSession(epoch);
      final profile = owner.profileId!;
      final cached = await owner.repository.privatePreference(profile, key);
      owner.requireSession(epoch);
      final fingerprint = widget.entry.files.firstOrNull?.fingerprint;
      PodcastTranscript? transcript;
      if (!refresh && cached['fingerprint'] == fingerprint && cached['document'] is Map) {
        try {
          transcript = PodcastTranscript.fromJson(sourceMap(cached['document']));
        } on Object {
          /* Re-fetch a damaged optional cache. */
        }
      }
      if (transcript == null) {
        final adapter = owner.adapter(widget.entry.sourceId);
        if (adapter is! PodcastRssSourceAdapter) {
          throw const SourceException(SourceFailure.unsupported);
        }
        transcript = await adapter.transcript(widget.entry);
        owner.requireSession(epoch);
        if (transcript == null) {
          throw const SourceException(SourceFailure.unavailable);
        }
        await owner.repository.savePrivatePreference(profile, key, {
          'fingerprint': fingerprint,
          'document': transcript.toJson(),
        });
      }
      owner.requireSession(epoch);
      if (mounted) {
        setState(() {
          _transcript = transcript;
          _loading = false;
          _error = null;
          _filter();
        });
      }
    } on Object catch (error) {
      if (mounted && owner.current(epoch)) {
        setState(() {
          _loading = false;
          _error = error;
        });
      }
    }
  }

  Future<void> _playAt(int? positionMs, SourcePlayback playback, bool active) async {
    _owner!.requireSession(_epoch!);
    if (active) {
      if (positionMs == null) {
        await playback.toggle();
      } else {
        await playback.seek(positionMs);
      }
      return;
    }
    final entry = widget.entry;
    if (entry.audio.isNotEmpty) {
      await playback.start(entry, entry.audio, seekOnStartMs: positionMs);
      return;
    }
    final videos = entry.files.where((file) => file.kind == SourceItemKind.video && !file.sampleOnly).toList();
    if (videos.isEmpty) throw const SourceException(SourceFailure.unsupported);
    await openSourceVideo(
      context,
      entry,
      videos,
      startAt: positionMs == null ? null : Duration(milliseconds: positionMs),
    );
  }

  Widget _untimedTranscript(BuildContext context) {
    final text = _transcript!.text;
    if (_query.isEmpty) return SelectableText(text);
    if (_matches.isEmpty) return Text(t.fileSources.noMatches);
    final match = _matches[_selected];
    final start = (match.start - 360).clamp(0, text.length);
    final end = (match.end + 360).clamp(0, text.length);
    final color = Theme.of(context).colorScheme;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Wrap(
          crossAxisAlignment: WrapCrossAlignment.center,
          spacing: 8,
          children: [
            OutlinedButton(
              onPressed: _selected == 0 ? null : () => setState(() => _selected--),
              child: Text(t.fileSources.previousPage),
            ),
            Semantics(
              liveRegion: true,
              child: Text('${t.fileSources.transcriptMatches} · ${_selected + 1} / ${_matches.length}'),
            ),
            OutlinedButton(
              onPressed: _selected + 1 == _matches.length ? null : () => setState(() => _selected++),
              child: Text(t.fileSources.nextPage),
            ),
          ],
        ),
        const SizedBox(height: 16),
        SelectableText.rich(
          TextSpan(
            children: [
              TextSpan(text: '${start == 0 ? '' : '…'}${text.substring(start, match.start)}'),
              TextSpan(
                text: text.substring(match.start, match.end),
                style: TextStyle(color: color.onSecondaryContainer, backgroundColor: color.secondaryContainer),
              ),
              TextSpan(text: '${text.substring(match.end, end)}${end == text.length ? '' : '…'}'),
            ],
          ),
        ),
      ],
    );
  }

  Future<void> _forget() async {
    final owner = _owner!, epoch = owner.generation;
    await sourceAction(context, () async {
      owner.requireSession(epoch);
      await owner.repository.forgetPreference(
        owner.profileId!,
        'podcast-transcript-v1:${sourceDigest(widget.entry.key)}',
      );
      if (mounted && owner.current(epoch)) {
        Navigator.pop(context);
      }
    });
  }

  @override
  void dispose() {
    _search.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final playback = context.watch<SourcePlayback>();
    final active = playback.entry?.key == widget.entry.key;
    final canSeek = active && playback.player?.state.seekable == true;
    final cues = _visible;
    final transcript = FocusedScrollScaffold(
      title: Text(t.subtitleAiUi.searchTranscript),
      actions: [
        IconButton(
          tooltip: t.fileSources.refresh,
          icon: const AppIcon(Symbols.refresh_rounded),
          onPressed: _loading
              ? null
              : () {
                  setState(() => _loading = true);
                  _load(refresh: true);
                },
        ),
        IconButton(
          tooltip: t.downloads.deleteDownload,
          icon: const AppIcon(Symbols.delete_outline_rounded),
          onPressed: _loading ? null : _forget,
        ),
      ],
      slivers: [
        if (_loading) const SliverToBoxAdapter(child: LinearProgressIndicator()),
        if (_error != null) SliverToBoxAdapter(child: SourceErrorMessage(message: sourceFailureText(_error!))),
        SliverToBoxAdapter(
          child: Padding(
            padding: const EdgeInsets.all(16),
            child: FocusableTextField(
              controller: _search,
              decoration: InputDecoration(labelText: t.common.search),
              onChanged: (value) => setState(() {
                _query = value.trim();
                _filter();
              }),
            ),
          ),
        ),
        if (_transcript?.cues.isNotEmpty == true && cues.isEmpty)
          SliverToBoxAdapter(
            child: Padding(padding: const EdgeInsets.all(16), child: Text(t.fileSources.noMatches)),
          )
        else if (_transcript?.cues.isNotEmpty == true)
          SliverList.builder(
            itemCount: cues.length,
            itemBuilder: (context, index) {
              final cue = cues[index];
              final active = canSeek && playback.positionMs >= cue.startMs && playback.positionMs <= cue.endMs;
              return FocusableListTile(
                selected: active,
                title: Text(cue.text),
                subtitle: Text(Duration(milliseconds: cue.startMs).toString().split('.').first),
                onTap: () => sourceAction(context, () => _playAt(cue.startMs, playback, canSeek)),
              );
            },
          )
        else if (_transcript != null)
          SliverToBoxAdapter(
            child: Padding(padding: const EdgeInsets.all(16), child: _untimedTranscript(context)),
          ),
      ],
    );
    if (PlatformDetector.isTVDevice()) return transcript;
    return FoldRegionBuilder(
      builder: (context, regions) {
        final usable = regions.usable(width: 280, height: 240);
        var readingPane = regions.largest;
        Rect? episodePane;
        if (regions.divided && usable.length >= 2) {
          readingPane = usable.reduce((a, b) => a.width * a.height >= b.width * b.height ? a : b);
          episodePane = usable.firstWhere((pane) => pane != readingPane);
        } else if (!regions.divided && regions.full.width >= 860) {
          final side = (regions.full.width * .32).clamp(280.0, 380.0).toDouble();
          final rtl = Directionality.of(context) == TextDirection.rtl;
          episodePane = Rect.fromLTWH(rtl ? regions.full.right - side : 0, 0, side, regions.full.height);
          readingPane = Rect.fromLTWH(rtl ? 0 : side, 0, regions.full.width - side, regions.full.height);
        }
        return Stack(
          children: [
            if (episodePane != null && _owner?.blocked == false)
              regions.place(
                context,
                episodePane,
                _episodePane(context, playback, active),
                key: const ValueKey('episode'),
              ),
            regions.place(context, readingPane, transcript, key: const ValueKey('transcript')),
          ],
        );
      },
    );
  }

  Widget _episodePane(BuildContext context, SourcePlayback playback, bool active) => Material(
    color: Theme.of(context).colorScheme.surfaceContainerLow,
    child: SafeArea(
      child: SingleChildScrollView(
        padding: const EdgeInsets.all(24),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            SizedBox.square(dimension: 116, child: SourceCover(entry: widget.entry)),
            const SizedBox(height: 16),
            Text(widget.entry.displayTitle, style: Theme.of(context).textTheme.headlineSmall),
            if (widget.entry.author.isNotEmpty) Text(widget.entry.author),
            const SizedBox(height: 16),
            FilledButton.icon(
              onPressed: () => sourceAction(context, () => _playAt(null, playback, active)),
              icon: AppIcon(active && playback.playing ? Symbols.pause_rounded : Symbols.play_arrow_rounded),
              label: Text(active ? (playback.playing ? t.common.pause : t.common.resume) : t.common.play),
            ),
            if (active)
              Padding(
                padding: const EdgeInsets.only(top: 12),
                child: Text(Duration(milliseconds: playback.positionMs).toString().split('.').first),
              ),
          ],
        ),
      ),
    ),
  );
}

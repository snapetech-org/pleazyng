import 'package:flutter/rendering.dart' show OverflowBoxFit;
import 'package:flutter/widgets.dart';
import '../parts/ng_fit_lines.dart';

/// Words a clamped line may not end on (S2-SPEC §2 "Type"): the clamp backs up one more word.
const Set<String> ngClampStopWords = {
  'the',
  'a',
  'an',
  'of',
  'and',
  'to',
  'in',
  'on',
  'for',
  'with',
  'as',
  'at',
  'by',
  'its',
  'his',
  'her',
  'is',
  'but',
  'or',
  'so',
  'nor',
  'yet',
};

const String _ellipsis = '…';

double _width(String text, TextStyle style, TextScaler scaler) {
  final painter = TextPainter(
    text: TextSpan(text: text, style: style),
    textDirection: TextDirection.ltr,
    maxLines: 1,
    textScaler: scaler,
  )..layout();
  final width = painter.width;
  painter.dispose();
  return width;
}

/// [text] clamped to [maxWidth] at a word boundary with an ellipsis, never cut mid-word and never ending on a
/// short function word ([ngClampStopWords]); the whole text when it fits. A first word that does not fit on its
/// own is the only case that falls back to a character clamp.
String ngFitWords(String text, TextStyle style, double maxWidth, {TextScaler scaler = TextScaler.noScaling}) {
  final trimmed = text.trim();
  if (trimmed.isEmpty || _width(trimmed, style, scaler) <= maxWidth) return trimmed;
  final words = trimmed.split(RegExp(r'\s+'));
  for (var count = words.length - 1; count >= 1; count--) {
    var end = count;
    while (end > 1 && ngClampStopWords.contains(_bare(words[end - 1]))) {
      end--;
    }
    final candidate = '${_stripTrailingPunctuation(words.take(end).join(' '))}$_ellipsis';
    if (_width(candidate, style, scaler) <= maxWidth) return candidate;
  }
  // One very long word: clamp by characters.
  final first = words.first;
  for (var length = first.length - 1; length > 0; length--) {
    final candidate = '${first.substring(0, length)}$_ellipsis';
    if (_width(candidate, style, scaler) <= maxWidth) return candidate;
  }
  return _ellipsis;
}

String _bare(String word) => word.toLowerCase().replaceAll(RegExp(r'[^a-z]'), '');

String _stripTrailingPunctuation(String text) => text.replaceFirst(RegExp(r'[\s,;:.\-–—]+$'), '');

/// A one-line text clamped with [ngFitWords] to the width it is given.
class NgFitText extends StatelessWidget {
  const NgFitText(this.text, {super.key, required this.style, this.textAlign = TextAlign.start});

  final String text;
  final TextStyle style;
  final TextAlign textAlign;

  @override
  Widget build(BuildContext context) => LayoutBuilder(
    builder: (context, constraints) {
      final scaler = MediaQuery.textScalerOf(context);
      final fitted = constraints.maxWidth.isFinite
          ? ngFitWords(text, style, constraints.maxWidth, scaler: scaler)
          : text;
      return Text(
        fitted,
        style: style,
        maxLines: 1,
        softWrap: false,
        overflow: TextOverflow.clip,
        textAlign: textAlign,
      );
    },
  );
}

/// "Title · year" on one line at most [maxWidth] wide: the title is clamped at a word boundary and the year is
/// always kept (S2 card captions).
class NgTitleYearText extends StatelessWidget {
  const NgTitleYearText({
    super.key,
    required this.title,
    required this.year,
    required this.titleStyle,
    required this.yearStyle,
    required this.maxWidth,
    this.alignEnd = false,
  });

  final String title;
  final String? year;
  final TextStyle titleStyle;
  final TextStyle yearStyle;
  final double maxWidth;
  final bool alignEnd;

  static const String separator = ' · ';

  /// Two lines, then the size steps down (never below 84%), so a title is whole wherever a smaller size holds it
  /// (Nick 12-11); only then is it clamped at a word.
  @override
  Widget build(BuildContext context) {
    final scaler = MediaQuery.textScalerOf(context);
    final suffix = year == null || year!.isEmpty ? '' : '$separator$year';
    final base = titleStyle.fontSize ?? 13;
    var scale = 1.0;
    var style = titleStyle;
    var shown = title;
    while (true) {
      style = titleStyle.copyWith(fontSize: base * scale);
      final painter = TextPainter(
        text: TextSpan(text: '$title$suffix', style: style),
        textDirection: TextDirection.ltr,
        maxLines: 2,
        textScaler: scaler,
      )..layout(maxWidth: maxWidth);
      final fits = !painter.didExceedMaxLines;
      painter.dispose();
      if (fits || scale <= 0.84) {
        if (!fits) shown = ngFitLines(title, style, maxWidth, 2, scaler: scaler);
        break;
      }
      scale = (scale - 0.08).clamp(0.84, 1.0);
    }
    return SizedBox(
      width: maxWidth,
      child: Text.rich(
        TextSpan(
          children: [
            TextSpan(text: shown, style: style),
            if (suffix.isNotEmpty) TextSpan(text: suffix, style: yearStyle),
          ],
        ),
        maxLines: 2,
        textAlign: alignEnd ? TextAlign.end : TextAlign.start,
      ),
    );
  }
}

/// One line of text that can be read whole while [active] (its card has focus): a line too long for its box waits a
/// moment, slides to its end, waits, and comes back to its ellipsis. It runs once per focus, so three posters cut to
/// the same "Star Wars: Epi…" can be told apart without a second caption line.
class NgSlideText extends StatefulWidget {
  const NgSlideText(this.text, {super.key, required this.style, required this.active});

  final String text;
  final TextStyle style;
  final bool active;

  /// Dp per second while sliding.
  static const double speed = 44;
  static const Duration hold = Duration(milliseconds: 900);

  @override
  State<NgSlideText> createState() => _NgSlideTextState();
}

class _NgSlideTextState extends State<NgSlideText> with SingleTickerProviderStateMixin {
  late final AnimationController _slide = AnimationController(vsync: this)..addStatusListener(_onStatus);
  double _overflow = 0;

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    if (!widget.active) return;
    _clearWithoutRebuild();
    _schedule();
  }

  @override
  void didUpdateWidget(NgSlideText old) {
    super.didUpdateWidget(old);
    if (old.text != widget.text || old.style != widget.style) {
      // The old measured distance may no longer be valid. Stop its animation
      // before measuring the replacement, especially when the new line fits.
      _clearWithoutRebuild();
    }
    if (widget.active && (!old.active || old.text != widget.text || old.style != widget.style)) {
      _schedule();
    } else if (!widget.active && old.active) {
      _reset();
    }
  }

  void _onStatus(AnimationStatus status) {
    if (status == AnimationStatus.completed) _reset();
  }

  void _reset() {
    final hadOverflow = _overflow != 0;
    _clearWithoutRebuild();
    if (hadOverflow && mounted) setState(() {});
  }

  void _clearWithoutRebuild() {
    _slide
      ..stop()
      ..value = 0;
    _overflow = 0;
  }

  /// Measures after layout: the box's width is not known before.
  void _schedule() {
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (!mounted || !widget.active || MediaQuery.disableAnimationsOf(context)) return;
      final box = context.findRenderObject();
      if (box is! RenderBox || !box.hasSize) return;
      final painter = TextPainter(
        text: TextSpan(text: widget.text, style: widget.style),
        textDirection: Directionality.of(context),
        textScaler: MediaQuery.textScalerOf(context),
        maxLines: 1,
      )..layout();
      final overflow = painter.width - box.size.width;
      painter.dispose();
      if (overflow <= 1) return;
      final travel = Duration(milliseconds: (overflow / NgSlideText.speed * 1000).round());
      setState(() => _overflow = overflow);
      _slide
        ..duration = NgSlideText.hold + travel + NgSlideText.hold + travel
        ..forward(from: 0);
    });
  }

  @override
  void dispose() {
    _slide.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    if (_overflow <= 0) {
      return Text(widget.text, maxLines: 1, overflow: TextOverflow.ellipsis, style: widget.style);
    }
    final hold = NgSlideText.hold.inMilliseconds.toDouble();
    final travel = (_overflow / NgSlideText.speed * 1000).roundToDouble();
    final position = TweenSequence<double>([
      TweenSequenceItem(tween: ConstantTween(0), weight: hold),
      TweenSequenceItem(tween: Tween(begin: 0, end: 1), weight: travel),
      TweenSequenceItem(tween: ConstantTween(1), weight: hold),
      TweenSequenceItem(tween: Tween(begin: 1, end: 0), weight: travel),
    ]).animate(_slide);
    final rtl = Directionality.of(context) == TextDirection.rtl;
    return ClipRect(
      child: AnimatedBuilder(
        animation: _slide,
        builder: (context, child) =>
            Transform.translate(offset: Offset((rtl ? 1 : -1) * _overflow * position.value, 0), child: child),
        child: OverflowBox(
          alignment: AlignmentDirectional.centerStart,
          minWidth: 0,
          maxWidth: double.infinity,
          fit: OverflowBoxFit.deferToChild,
          child: Text(widget.text, maxLines: 1, softWrap: false, overflow: TextOverflow.visible, style: widget.style),
        ),
      ),
    );
  }
}

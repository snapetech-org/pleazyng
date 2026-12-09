import 'package:flutter/widgets.dart';

/// Whether an application window can still be seen. Losing keyboard focus,
/// opening a system sheet, and entering picture-in-picture are not hiding.
bool hasVisibleUi(AppLifecycleState? state) => switch (state) {
  null || AppLifecycleState.resumed || AppLifecycleState.inactive => true,
  AppLifecycleState.hidden || AppLifecycleState.paused || AppLifecycleState.detached => false,
};

/// One visibility signal per Flutter engine, shared by image consumers and
/// their request queue. Audio, downloads and native video have separate owners.
class UiMemoryLifecycle extends ValueNotifier<bool> with WidgetsBindingObserver {
  UiMemoryLifecycle() : super(true);

  static final instance = UiMemoryLifecycle();
  bool _started = false;
  int _generation = 0;
  ValueChanged<bool>? _onVisibility;
  VoidCallback? _trim;

  void start({required ValueChanged<bool> onVisibility, required VoidCallback trim}) {
    if (_started) return;
    _started = true;
    _onVisibility = onVisibility;
    _trim = trim;
    WidgetsBinding.instance.addObserver(this);
    final visible = hasVisibleUi(WidgetsBinding.instance.lifecycleState);
    if (value == visible) {
      onVisibility(visible);
    } else {
      _setVisible(visible);
    }
  }

  void stop() {
    if (!_started) return;
    WidgetsBinding.instance.removeObserver(this);
    _started = false;
    ++_generation;
    _onVisibility = null;
    _trim = null;
    value = true;
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) => _setVisible(hasVisibleUi(state));

  void _setVisible(bool visible) {
    if (value == visible) return;
    final generation = ++_generation;
    // Block queued requests before image listeners are detached, so work
    // completing during teardown cannot repopulate a hidden UI's cache.
    _onVisibility?.call(visible);
    value = visible;
    if (visible) return;
    _trim?.call();
    final binding = WidgetsBinding.instance;
    binding.addPostFrameCallback((_) {
      if (!value && generation == _generation) _trim?.call();
    });
    // A hidden/paused engine stops requesting frames. Flush the one pending
    // widget teardown anyway: merely marking Image widgets dirty leaves their
    // ImageInfo/listeners resident until the next foreground frame. A warm-up
    // frame is scheduled asynchronously and does not start an animation loop.
    binding.scheduleWarmUpFrame();
  }
}

import 'package:flutter/material.dart';
import 'package:webview_flutter_platform_interface/webview_flutter_platform_interface.dart';
import 'package:webview_flutter_tizen/webview_flutter_tizen.dart';

import '../../games/moonlight_web_invite.dart';

/// Uses Samsung's embedded web engine on Tizen TVs. The receiver and its
/// controller are scoped to one invitation and retired when the page closes.
class TizenMoonlightSurface extends StatefulWidget {
  const TizenMoonlightSurface({super.key, required this.invite, required this.onError});

  final MoonlightWebInvite invite;
  final VoidCallback onError;
  static bool get available => WebViewPlatform.instance is TizenWebViewPlatform;

  @override
  State<TizenMoonlightSurface> createState() => TizenMoonlightSurfaceState();
}

class TizenMoonlightSurfaceState extends State<TizenMoonlightSurface> {
  PlatformWebViewController? _controller;
  PlatformWebViewWidget? _view;
  late final Future<void> _attach;

  @override
  void initState() {
    super.initState();
    _attach = _open();
  }

  Future<void> _open() async {
    try {
      final platform = WebViewPlatform.instance! as TizenWebViewPlatform;
      final controller = platform.createPlatformWebViewController(const PlatformWebViewControllerCreationParams());
      final navigation = platform.createPlatformNavigationDelegate(const PlatformNavigationDelegateCreationParams());
      await navigation.setOnNavigationRequest((request) {
        final uri = Uri.tryParse(request.url);
        return uri != null && widget.invite.permits(uri) ? NavigationDecision.navigate : NavigationDecision.prevent;
      });
      await navigation.setOnWebResourceError((error) {
        if (mounted && error.isForMainFrame != false) widget.onError();
      });
      await navigation.setOnHttpError((error) {
        if (mounted && error.request?.uri == widget.invite.url) widget.onError();
      });
      await controller.setPlatformNavigationDelegate(navigation);
      await controller.setJavaScriptMode(JavaScriptMode.unrestricted);
      if (!mounted) return;
      setState(() {
        _controller = controller;
        _view = platform.createPlatformWebViewWidget(PlatformWebViewWidgetCreationParams(controller: controller));
      });
      await controller.loadRequest(LoadRequestParams(uri: widget.invite.url));
    } catch (_) {
      if (mounted) widget.onError();
    }
  }

  Future<Object?> evaluate(String javascript) async {
    await _attach;
    if (!mounted) return null;
    return _controller?.runJavaScriptReturningResult(javascript);
  }

  @override
  Widget build(BuildContext context) => _view?.build(context) ?? const Center(child: CircularProgressIndicator());
}

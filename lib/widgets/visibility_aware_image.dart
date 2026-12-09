import 'package:flutter/foundation.dart';
import 'package:flutter/rendering.dart';
import 'package:flutter/widgets.dart';

import '../services/ui_memory_lifecycle.dart';

/// Disposes an image subtree while its application's windows are hidden.
/// Keeping only a provider/URL in the parent preserves navigation and scroll
/// state without retaining the Image state's decoded pixels or stream handles.
class VisibilityAwareImage extends StatefulWidget {
  const VisibilityAwareImage({super.key, required this.builder, this.placeholder, this.visibility});

  final WidgetBuilder builder;
  final Widget? placeholder;
  final ValueListenable<bool>? visibility;

  @override
  State<VisibilityAwareImage> createState() => _VisibilityAwareImageState();
}

class _VisibilityAwareImageState extends State<VisibilityAwareImage> {
  Size? _lastSize;

  @override
  Widget build(BuildContext context) => ValueListenableBuilder<bool>(
    valueListenable: widget.visibility ?? UiMemoryLifecycle.instance,
    builder: (context, visible, _) {
      if (visible) {
        return _RememberImageSize(onLayout: (size) => _lastSize = size, child: widget.builder(context));
      }
      // Retain geometry as well as parent state. Collapsing an intrinsic-size
      // cover while hidden can clamp a scroll position before the user returns.
      final size = _lastSize;
      return size != null
          ? SizedBox.fromSize(size: size, child: widget.placeholder)
          : widget.placeholder ?? const SizedBox.shrink();
    },
  );
}

class _RememberImageSize extends SingleChildRenderObjectWidget {
  const _RememberImageSize({required this.onLayout, required super.child});
  final ValueChanged<Size> onLayout;

  @override
  _ImageSizeBox createRenderObject(BuildContext context) => _ImageSizeBox(onLayout);

  @override
  void updateRenderObject(BuildContext context, _ImageSizeBox renderObject) => renderObject.onLayout = onLayout;
}

class _ImageSizeBox extends RenderProxyBox {
  _ImageSizeBox(this.onLayout);
  ValueChanged<Size> onLayout;

  @override
  void performLayout() {
    super.performLayout();
    onLayout(size);
  }
}

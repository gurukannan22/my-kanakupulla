import 'dart:math' as math;

import 'package:flutter/rendering.dart';
import 'package:flutter/widgets.dart';

/// Keeps a page still while the keyboard moves for something else, such as a
/// sheet or page above it. Android reports a new keyboard height on every
/// frame, so without this every open page lays itself out again each time.
///
/// The page in front follows the keyboard as usual. A page that is covered,
/// or closing, keeps its last height until the keyboard has gone.
class KeyboardStill extends StatefulWidget {
  const KeyboardStill({super.key, required this.child});
  final Widget child;

  @override
  State<KeyboardStill> createState() => _KeyboardStillState();
}

class _KeyboardStillState extends State<KeyboardStill> {
  ModalRoute<Object?>? _route;
  late MediaQueryData _media;
  bool _following = false;

  /// The keyboard height the page is laid out for, and the last real one.
  double _held = 0;
  double? _last;

  @override
  void initState() {
    super.initState();
    FocusManager.instance.addListener(_focusChanged);
  }

  @override
  void dispose() {
    FocusManager.instance.removeListener(_focusChanged);
    super.dispose();
  }

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    _media = MediaQuery.of(context);
    _route = ModalRoute.of(context);
    _update();
  }

  /// A field here can take over a keyboard that is already open, and then its
  /// height never changes.
  void _focusChanged() {
    if (!mounted || _following || _media.viewInsets.bottom == 0) return;
    _update();
    if (_following) setState(() {});
  }

  void _update() {
    final now = _media.viewInsets.bottom;
    final covered = !(_route?.isCurrent ?? true);
    if (covered) {
      _following = false;
    } else if (!_following) {
      final last = _last;
      _following = now == 0 || (last != null && now > last) || _typingHere;
    }
    if (_following || now == 0) _held = now;
    _last = now;
  }

  bool get _typingHere {
    final focused = FocusManager.instance.primaryFocus?.context;
    if (focused == null ||
        focused.findAncestorWidgetOfExactType<EditableText>() == null) {
      return false;
    }
    var here = false;
    focused.visitAncestorElements((element) {
      here = element == context;
      return !here;
    });
    return here;
  }

  @override
  Widget build(BuildContext context) => MediaQuery(
    data: _held == _media.viewInsets.bottom
        ? _media
        : _media.copyWith(
            viewInsets: _media.viewInsets.copyWith(bottom: _held),
            padding: _media.padding.copyWith(
              bottom: math.max(0, _media.viewPadding.bottom - _held),
            ),
          ),
    child: widget.child,
  );
}

/// Space for the keyboard under a sheet. Only this padding changes as the
/// keyboard moves, so never read `viewInsets` in the sheet's own build.
class KeyboardPadding extends StatelessWidget {
  const KeyboardPadding({
    super.key,
    this.padding = EdgeInsets.zero,
    required this.child,
  });

  /// Space kept around [child] with or without the keyboard.
  final EdgeInsets padding;
  final Widget child;

  @override
  Widget build(BuildContext context) => KeyboardStill(
    child: _InsetPadding(padding: padding, child: child),
  );
}

class _InsetPadding extends StatelessWidget {
  const _InsetPadding({required this.padding, required this.child});
  final EdgeInsets padding;
  final Widget child;

  @override
  Widget build(BuildContext context) => Padding(
    padding:
        padding +
        EdgeInsets.only(bottom: MediaQuery.viewInsetsOf(context).bottom),
    child: KeyboardFree(child: child),
  );
}

/// Hides the keyboard's height from [child], for parts that already sit above
/// or behind it. Many Material widgets, such as avatars, rebuild on any
/// change to [MediaQuery], so a moving height would redraw them every frame.
class KeyboardFree extends StatelessWidget {
  const KeyboardFree({super.key, this.behind = false, required this.child});

  /// True where the keyboard slides over [child], which then also keeps its
  /// space for the system bar.
  final bool behind;
  final Widget child;

  @override
  Widget build(BuildContext context) {
    final media = MediaQuery.of(context);
    return MediaQuery(
      data: media.copyWith(
        viewInsets: media.viewInsets.copyWith(bottom: 0),
        padding: behind && media.viewInsets.bottom > 0
            ? media.padding.copyWith(bottom: media.viewPadding.bottom)
            : null,
      ),
      child: child,
    );
  }
}

/// Skips resizing [child] while it is [hidden], such as a tab that is not
/// chosen. It takes the new size when it shows again.
class HiddenHold extends SingleChildRenderObjectWidget {
  const HiddenHold({super.key, required this.hidden, super.child});
  final bool hidden;

  @override
  RenderObject createRenderObject(BuildContext context) =>
      _RenderHiddenHold(hidden);

  @override
  void updateRenderObject(BuildContext context, RenderObject renderObject) =>
      (renderObject as _RenderHiddenHold).hidden = hidden;
}

class _RenderHiddenHold extends RenderProxyBox {
  _RenderHiddenHold(this._hidden);
  bool _hidden;
  BoxConstraints? _shown;

  set hidden(bool value) {
    if (value == _hidden) return;
    _hidden = value;
    markNeedsLayout();
  }

  @override
  bool get sizedByParent => true;

  @override
  Size computeDryLayout(BoxConstraints constraints) => constraints.biggest;

  @override
  void performLayout() {
    if (!_hidden || _shown == null) _shown = constraints;
    child?.layout(_shown!);
  }
}

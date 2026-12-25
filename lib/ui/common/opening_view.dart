import 'dart:async';
import 'dart:math' as math;

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import '../theme.dart';
import 'brand.dart';
import 'control_animation.dart';

/// The logo as the native splash draws it.
const openingLogo = AssetImage(BrandAssets.logoForeground);

/// Loads the logo before the first frame, so it does not blink when Flutter
/// takes over from the native splash. A missing logo never blocks opening.
Future<void> loadOpeningLogo() {
  final loaded = Completer<void>();
  final stream = openingLogo.resolve(ImageConfiguration.empty);
  late final ImageStreamListener listener;
  void done() {
    if (loaded.isCompleted) return;
    loaded.complete();
    stream.removeListener(listener);
  }

  listener = ImageStreamListener((image, _) {
    image.dispose();
    done();
  }, onError: (_, _) => done());
  stream.addListener(listener);
  return loaded.future;
}

/// Continues the native splash while the backend or the local book opens.
class OpeningView extends StatefulWidget {
  const OpeningView({super.key, this.clock});

  final Stopwatch? clock;

  @override
  State<OpeningView> createState() => _OpeningViewState();
}

class _OpeningViewState extends State<OpeningView>
    with SingleTickerProviderStateMixin {
  static final _slow = kRevealDuration + kMeterDuration;
  late final AnimationController _name;
  Timer? _spinnerTimer;
  bool _slowOpening = false;

  @override
  void initState() {
    super.initState();
    final elapsed = widget.clock?.elapsed ?? Duration.zero;
    _name = AnimationController(
      vsync: this,
      duration: kRevealDuration,
      value: (elapsed.inMicroseconds / kRevealDuration.inMicroseconds).clamp(
        0.0,
        1.0,
      ),
    );
    final remaining = _slow - elapsed;
    _slowOpening = remaining <= Duration.zero;
    if (!_slowOpening) {
      _spinnerTimer = Timer(
        remaining,
        () => setState(() => _slowOpening = true),
      );
    }
  }

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    if (MediaQuery.disableAnimationsOf(context)) {
      _name.value = 1;
    } else if (!_name.isCompleted && !_name.isAnimating) {
      _name.forward();
    }
  }

  @override
  void dispose() {
    _spinnerTimer?.cancel();
    _name.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => AnnotatedRegion(
    value: SystemUiOverlayStyle.light,
    child: Scaffold(
      backgroundColor: BrandAssets.tileColor,
      body: LayoutBuilder(
        builder: (context, bounds) {
          // Same padded graphic and size as the Android 12 splash drawable.
          final size = math.min(
            288.0,
            math.min(bounds.maxWidth, bounds.maxHeight),
          );
          return Stack(
            fit: StackFit.expand,
            children: [
              Center(
                child: Image(
                  image: openingLogo,
                  width: size,
                  height: size,
                  excludeFromSemantics: true,
                ),
              ),
              Positioned(
                top: bounds.maxHeight / 2 + size / 5,
                left: K.s4,
                right: K.s4,
                bottom: 0,
                child: SingleChildScrollView(
                  child: FadeTransition(
                    opacity: _name,
                    child: Column(
                      children: [
                        SlideTransition(
                          position: _name.drive(
                            Tween(
                              begin: const Offset(0, .12),
                              end: Offset.zero,
                            ).chain(CurveTween(curve: Curves.easeOut)),
                          ),
                          child: Text(
                            'kanakupulla.',
                            textAlign: TextAlign.center,
                            style: K.h1.copyWith(color: BrandAssets.wordDark),
                          ),
                        ),
                        if (_slowOpening) ...[
                          const SizedBox(height: K.s4),
                          if (MediaQuery.disableAnimationsOf(context))
                            Text('Opening…', style: K.headerNote)
                          else
                            const CircularProgressIndicator(color: K.onTint),
                        ],
                      ],
                    ),
                  ),
                ),
              ),
            ],
          );
        },
      ),
    ),
  );
}

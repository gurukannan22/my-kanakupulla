import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter/cupertino.dart' show CupertinoThemeData;
import 'package:google_fonts/google_fonts.dart';

export '../domain/money.dart' show money;
import 'common/control_animation.dart';
import 'common/page_tint.dart';
import 'common/press_scale.dart';
import 'common/screenshot_gesture_guard.dart';

/// Use platform fonts by default, avoiding a first-launch font download.
bool kUseGoogleFonts = false;

/// A soft background/foreground pair used for icon squares and tiles.
class Tone {
  const Tone(this.bg, this.fg);
  final Color bg, fg;
}

/// Design tokens: white or near-black pages, cool grey fields and tabular
/// figures. Action colours are not here: they come from the page's own colour
/// through `context.tint` and `context.tintInk` (`common/page_tint.dart`).
abstract final class K {
  /// True while the light palette is in use. Set by [buildTheme].
  static bool light = false;

  static Color _c(int day, int night) => Color(light ? day : night);

  static Color get canvas => _c(0xffffffff, 0xff10161e);
  static Color get surface => _c(0xffffffff, 0xff18202a);
  static Color get text => _c(0xff17202b, 0xffeef2f7);
  static Color get muted => _c(0xff5a6675, 0xffa3afbd);
  static Color get faint => _c(0xff667282, 0xff919dab);
  static Color get positive => _c(0xff12693b, 0xff7fdca4);

  /// Money out on a record.
  static Color get negative => _c(0xffb3261e, 0xffff8a80);
  static Color get border => _c(0xffe3e8ee, 0xff2a3440);
  static Color get divider => _c(0xffe9edf2, 0xff242e39);

  /// Fields, quiet chips and grouped notes.
  static Color get soft => _c(0xffeff3f8, 0xff1d2630);
  static Color get hover => _c(0xffe3e8ee, 0xff2a3440);
  static Color get eyebrowColor => muted;
  static Color get accentDot => muted;

  /// Under white text on a button that deletes.
  static const destructiveFill = Color(0xffa3300f);
  static Color get destructive => _c(0xffa3300f, 0xffffb199);
  static Color get expense => _c(0xffb4521a, 0xfff0925a);
  static Color get income => _c(0xff12693b, 0xff3fa66a);
  static Color get transfer => _c(0xff2f62b5, 0xff8fb4f2);

  /// Text, icons and quiet fills on a coloured header.
  static const onTint = Color(0xffffffff);
  static const onTintMuted = Color(0xf0ffffff);
  static const onTintFill = Color(0x2effffff);

  /// Under white text on a header, where a lighter fill would hide it.
  static const onTintTrack = Color(0x33000000);

  /// Outline for chips and outlined buttons.
  static Color get outline => _c(0xffc7d0da, 0xff3c4855);

  /// Empty part of progress bars and meters.
  static Color get track => _c(0xffe3e8ee, 0xff2a3440);

  /// Menus and anything that floats over the page.
  static Color get raised => _c(0xffffffff, 0xff202a35);

  /// Picks [dark] or [lightValue] for one-off colours outside the palette.
  static Color pick(Color dark, Color lightValue) => light ? lightValue : dark;

  static Color get keypad => soft;

  static Tone get sage => light
      ? const Tone(Color(0xffe3f4e8), Color(0xff1e7a43))
      : const Tone(Color(0xff1f3326), Color(0xff7fd39a));
  static Tone get peach => light
      ? const Tone(Color(0xfffdeee2), Color(0xffb35614))
      : const Tone(Color(0xff3a2a1e), Color(0xfff0a46a));
  static Tone get lilac => light
      ? const Tone(Color(0xffefe8fb), Color(0xff6a46b8))
      : const Tone(Color(0xff2e2540), Color(0xffc2a6ec));
  static Tone get blue => light
      ? const Tone(Color(0xffe6eefb), Color(0xff2f5fb3))
      : const Tone(Color(0xff1e2a40), Color(0xff8fb4f2));
  static Tone get sand => light
      ? const Tone(Color(0xfffbf3dc), Color(0xff86650c))
      : const Tone(Color(0xff3a321e), Color(0xffe6c56c));

  static Tone get badgeGreen => light
      ? const Tone(Color(0xffe3f4e8), Color(0xff1b7a40))
      : const Tone(Color(0xff1f3326), Color(0xff6fd08f));
  static Tone get badgeAmber => light
      ? const Tone(Color(0xfffdf1dc), Color(0xff8f5a00))
      : const Tone(Color(0xff3a2e1a), Color(0xfff0b35c));
  static Tone get badgeRed => light
      ? const Tone(Color(0xfffde7e7), Color(0xffc62828))
      : const Tone(Color(0xff3d1f1f), Color(0xffff8a80));

  static Tone get notice => light
      ? const Tone(Color(0xffeff3f8), Color(0xff17202b))
      : const Tone(Color(0xff1d2630), Color(0xffeef2f7));
  static Tone get noticeWarn => light
      ? const Tone(Color(0xfffff1cc), Color(0xff6b4a00))
      : const Tone(Color(0xff3a2f12), Color(0xffffd98a));

  static const pad = 14.0;

  /// Space between a row's content and its own edge, so that text lines up
  /// 20 from the screen while cards and fields sit at [pad].
  static const rowPad = 6.0;

  /// Corner radius scale. Cards use [radius]; pick the nearest step instead of
  /// a one-off value so surfaces read as one family.
  static const rBar = 3.0;
  static const rXs = 6.0;
  static const rSm = 16.0;
  static const rMd = 20.0;
  static const rLg = 28.0;
  static const rXl = 28.0;
  static const rPill = 999.0;
  static const radius = rMd;

  /// Spacing scale on a 4dp rhythm.
  static const s1 = 4.0;
  static const s2 = 8.0;
  static const s3 = 12.0;
  static const s4 = 16.0;
  static const s5 = 20.0;
  static const s6 = 24.0;
  static const s8 = 32.0;

  /// Shared masked figure shown while balances are hidden.
  static const masked = '₹ ••••';

  /// Hanken Grotesk, bundled. Null under Google Fonts.
  static String? get font => kUseGoogleFonts ? null : 'HankenGrotesk';

  /// Hanken has no ₹, so that one glyph comes from the phone's own font.
  static const fontFallback = ['Roboto', 'sans-serif'];

  static TextStyle _s(
    double size,
    FontWeight weight, {
    double height = 1.35,
    double tracking = 0,
    Color? color,
  }) => TextStyle(
    fontFamily: font,
    fontFamilyFallback: fontFallback,
    fontSize: size,
    fontWeight: weight,
    height: height,
    letterSpacing: tracking,
    color: color ?? text,
    fontFeatures: const [FontFeature.tabularFigures()],
  );

  static TextStyle get h1 =>
      _s(29, FontWeight.w600, height: 1.12, tracking: -.5);
  static TextStyle get h2 =>
      _s(20, FontWeight.w600, height: 1.2, tracking: -.3);
  static TextStyle get h3 =>
      _s(18, FontWeight.w600, height: 1.25, tracking: -.2);
  static TextStyle get title => _s(16, FontWeight.w600, height: 1.3);
  static TextStyle get body =>
      _s(14.5, FontWeight.w400, height: 1.4, color: muted);
  static TextStyle get bodyStrong => _s(15, FontWeight.w600);
  static TextStyle get small => _s(13.5, FontWeight.w400, color: muted);
  static TextStyle get label => _s(13, FontWeight.w500, color: muted);
  static TextStyle get eyebrow => _s(17, FontWeight.w600, tracking: -.2);
  static TextStyle get amount => _s(16.5, FontWeight.w600, tracking: -.2);
  static TextStyle get metric =>
      _s(27, FontWeight.w600, height: 1.1, tracking: -.8);
  static TextStyle get heroAmount =>
      _s(48, FontWeight.w600, height: 1.1, tracking: -1.6, color: onTint);

  /// Captions on the coloured header.
  static TextStyle get headerNote =>
      _s(14.5, FontWeight.w400, color: onTintMuted);
}

/// A filled field's rounded edge, with the label inside above its value.
class SoftFieldBorder extends OutlineInputBorder {
  const SoftFieldBorder({super.borderSide, super.borderRadius});

  @override
  bool get isOutline => false;

  @override
  SoftFieldBorder copyWith({
    BorderSide? borderSide,
    BorderRadius? borderRadius,
    double? gapPadding,
  }) => SoftFieldBorder(
    borderSide: borderSide ?? this.borderSide,
    borderRadius: borderRadius ?? this.borderRadius,
  );

  /// A whole ring: the label sits inside, so no gap is cut for it.
  @override
  void paint(
    Canvas canvas,
    Rect rect, {
    double? gapStart,
    double gapExtent = 0,
    double gapPercentage = 0,
    TextDirection? textDirection,
  }) => super.paint(canvas, rect, textDirection: textDirection);

  @override
  SoftFieldBorder scale(double t) => SoftFieldBorder(
    borderSide: borderSide.scale(t),
    borderRadius: borderRadius * t,
  );

  @override
  ShapeBorder? lerpFrom(ShapeBorder? a, double t) => a is SoftFieldBorder
      ? SoftFieldBorder(
          borderSide: BorderSide.lerp(a.borderSide, borderSide, t),
          borderRadius: BorderRadius.lerp(a.borderRadius, borderRadius, t)!,
        )
      : super.lerpFrom(a, t);

  @override
  ShapeBorder? lerpTo(ShapeBorder? b, double t) => b is SoftFieldBorder
      ? SoftFieldBorder(
          borderSide: BorderSide.lerp(borderSide, b.borderSide, t),
          borderRadius: BorderRadius.lerp(borderRadius, b.borderRadius, t)!,
        )
      : super.lerpTo(b, t);
}

/// Buttons round off a little less while a finger is on them.
WidgetStateProperty<OutlinedBorder> morphingShape({
  double rest = K.rSm,
  double pressed = K.s3,
}) => WidgetStateProperty.resolveWith(
  (s) => RoundedRectangleBorder(
    borderRadius: BorderRadius.circular(
      s.contains(WidgetState.pressed) ? pressed : rest,
    ),
  ),
);

TextTheme _textTheme(TextTheme base) => kUseGoogleFonts
    ? base.apply(fontFamily: GoogleFonts.dmSans().fontFamily)
    : base;

final _tinted = <(Brightness, Color, bool), ThemeData>{};

/// The theme with buttons, switches, links and app bar in [tint], a colour
/// already deep enough for white text.
ThemeData tintedTheme(Brightness brightness, Color tint) =>
    _tinted[(brightness, tint, kUseGoogleFonts)] ??= buildTheme(
      brightness,
      tint,
    );

ThemeData buildTheme([
  Brightness brightness = Brightness.dark,
  Color tint = PageTint.slate,
]) {
  K.light = brightness == Brightness.light;
  final dark = !K.light;
  final ink = dark ? paleTint(tint) : tint;
  final base = ThemeData(
    useMaterial3: true,
    fontFamily: K.font,
    fontFamilyFallback: K.fontFallback,
    brightness: brightness,
    colorScheme: ColorScheme.fromSeed(
      seedColor: tint,
      brightness: brightness,
      primary: tint,
      onPrimary: Colors.white,
      surface: K.surface,
      onSurface: K.text,
      error: K.destructive,
    ),
    scaffoldBackgroundColor: K.canvas,
    splashFactory: InkSparkle.splashFactory,
    pageTransitionsTheme: const PageTransitionsTheme(
      builders: {
        TargetPlatform.android: SnappyPageTransitionsBuilder(),
        TargetPlatform.iOS: SnappyPageTransitionsBuilder(),
        TargetPlatform.macOS: SnappyPageTransitionsBuilder(),
        TargetPlatform.linux: SnappyPageTransitionsBuilder(),
        TargetPlatform.windows: SnappyPageTransitionsBuilder(),
        TargetPlatform.fuchsia: SnappyPageTransitionsBuilder(),
      },
    ),
    cupertinoOverrideTheme: CupertinoThemeData(primaryColor: ink),
  );
  final buttonText = TextStyle(
    fontFamily: K.font,
    fontFamilyFallback: K.fontFallback,
    fontSize: 16.5,
    fontWeight: FontWeight.w600,
  );
  SoftFieldBorder field(Color c, [double w = 1]) => SoftFieldBorder(
    borderRadius: BorderRadius.circular(K.rSm),
    borderSide: BorderSide(color: c, width: w),
  );
  return base.copyWith(
    textTheme: _textTheme(base.textTheme)
        .apply(bodyColor: K.text, displayColor: K.text)
        // What fields hold.
        .copyWith(bodyLarge: K.title.copyWith(fontWeight: FontWeight.w500)),
    appBarTheme: AppBarTheme(
      backgroundColor: tint,
      foregroundColor: K.onTint,
      surfaceTintColor: Colors.transparent,
      systemOverlayStyle: SystemUiOverlayStyle.light,
      elevation: 0,
      scrolledUnderElevation: 0,
      centerTitle: false,
      titleSpacing: 0,
      titleTextStyle: K.h1.copyWith(fontSize: 23, color: K.onTint),
    ),
    navigationBarTheme: NavigationBarThemeData(
      height: 64,
      elevation: 0,
      backgroundColor: K.canvas,
      surfaceTintColor: Colors.transparent,
      indicatorColor: Colors.transparent,
      iconTheme: WidgetStateProperty.resolveWith(
        (s) => IconThemeData(
          color: s.contains(WidgetState.selected) ? ink : K.muted,
          size: 24,
        ),
      ),
    ),
    filledButtonTheme: FilledButtonThemeData(
      style: FilledButton.styleFrom(
        backgroundColor: tint,
        foregroundColor: Colors.white,
        minimumSize: const Size(0, 52),
        textStyle: buttonText,
        foregroundBuilder: pressLabelBuilder,
      ).copyWith(shape: morphingShape()),
    ),
    outlinedButtonTheme: OutlinedButtonThemeData(
      style: OutlinedButton.styleFrom(
        foregroundColor: K.text,
        backgroundColor: Colors.transparent,
        minimumSize: const Size(0, 52),
        side: BorderSide(color: K.outline),
        textStyle: buttonText,
        foregroundBuilder: pressLabelBuilder,
      ).copyWith(shape: morphingShape()),
    ),
    textButtonTheme: TextButtonThemeData(
      style: TextButton.styleFrom(
        foregroundColor: ink,
        textStyle: buttonText,
        foregroundBuilder: pressLabelBuilder,
      ).copyWith(shape: morphingShape()),
    ),
    iconButtonTheme: const IconButtonThemeData(
      style: ButtonStyle(foregroundBuilder: pressIconBuilder),
    ),
    inputDecorationTheme: InputDecorationTheme(
      errorMaxLines: 3,
      helperMaxLines: 3,
      filled: true,
      fillColor: K.soft,
      labelStyle: K.body,
      floatingLabelStyle: K.body.copyWith(fontSize: 16.5),
      hintStyle: K.title.copyWith(fontWeight: FontWeight.w400, color: K.muted),
      border: field(Colors.transparent, 0),
      enabledBorder: field(Colors.transparent, 0),
      focusedBorder: field(ink, 2),
      errorBorder: field(K.destructive),
      helperStyle: K.small,
      errorStyle: K.small.copyWith(color: K.destructive),
      prefixStyle: K.title.copyWith(fontWeight: FontWeight.w500),
      contentPadding: const EdgeInsets.fromLTRB(K.s4, 9, K.s3, 9),
    ),
    listTileTheme: ListTileThemeData(
      titleTextStyle: K.title,
      subtitleTextStyle: K.small,
      contentPadding: const EdgeInsets.symmetric(horizontal: K.rowPad),
    ),
    switchTheme: SwitchThemeData(
      padding: EdgeInsets.zero,
      thumbColor: WidgetStateProperty.resolveWith(
        (s) => s.contains(WidgetState.selected) ? Colors.white : K.muted,
      ),
      trackColor: WidgetStateProperty.resolveWith(
        (s) => s.contains(WidgetState.selected) ? tint : K.hover,
      ),
      trackOutlineColor: WidgetStatePropertyAll(K.border),
    ),
    chipTheme: ChipThemeData(
      color: WidgetStateProperty.resolveWith(
        (s) => s.contains(WidgetState.selected) ? tint : K.soft,
      ),
      labelStyle: K.label.copyWith(
        fontSize: 14,
        fontWeight: FontWeight.w600,
        color: WidgetStateColor.resolveWith(
          (s) => s.contains(WidgetState.selected) ? Colors.white : K.text,
        ),
      ),
      showCheckmark: false,
      side: BorderSide.none,
      shape: const StadiumBorder(),
      padding: const EdgeInsets.symmetric(horizontal: K.s2, vertical: 10),
    ),
    dividerTheme: DividerThemeData(color: K.divider, space: 1),
    drawerTheme: DrawerThemeData(
      backgroundColor: K.surface,
      surfaceTintColor: Colors.transparent,
      shape: const RoundedRectangleBorder(),
      width: 300,
    ),
    tabBarTheme: TabBarThemeData(
      // Tabs sit on the page's coloured top.
      labelColor: K.onTint,
      unselectedLabelColor: K.onTintMuted,
      indicatorSize: TabBarIndicatorSize.label,
      indicatorAnimation: TabIndicatorAnimation.elastic,
      indicator: const UnderlineTabIndicator(
        borderSide: BorderSide(color: K.onTint, width: 3),
        borderRadius: BorderRadius.vertical(top: Radius.circular(3)),
      ),
      splashBorderRadius: BorderRadius.circular(K.rLg),
      dividerColor: Colors.transparent,
      labelStyle: TextStyle(
        fontFamily: K.font,
        fontSize: 15,
        fontWeight: FontWeight.w600,
      ),
      unselectedLabelStyle: TextStyle(
        fontFamily: K.font,
        fontSize: 15,
        fontWeight: FontWeight.w600,
      ),
    ),
    popupMenuTheme: PopupMenuThemeData(
      color: K.raised,
      surfaceTintColor: Colors.transparent,
      elevation: 6,
      shadowColor: const Color(0x401c2433),
      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(K.rMd)),
    ),
    bottomSheetTheme: BottomSheetThemeData(
      backgroundColor: K.surface,
      surfaceTintColor: Colors.transparent,
      showDragHandle: true,
      dragHandleColor: K.outline,
      dragHandleSize: const Size(38, 4.5),
      shape: const RoundedRectangleBorder(
        borderRadius: BorderRadius.vertical(top: Radius.circular(K.rXl)),
      ),
    ),
    dialogTheme: DialogThemeData(
      titleTextStyle: K.h2,
      contentTextStyle: K.body,
      insetPadding: const EdgeInsets.symmetric(horizontal: 20, vertical: 24),
      backgroundColor: K.surface,
      surfaceTintColor: Colors.transparent,
      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(K.rXl)),
    ),
    snackBarTheme: SnackBarThemeData(
      behavior: SnackBarBehavior.floating,
      backgroundColor: dark ? const Color(0xff2f3b48) : const Color(0xff1f2a36),
      contentTextStyle: TextStyle(
        fontFamily: K.font,
        fontSize: 15,
        color: const Color(0xfff2f4f7),
      ),
      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(K.rSm)),
    ),
  );
}

/// Touch lists get a short, native-style spring at their edges without a
/// second Android stretch effect; accessibility keeps standard clamping.
class FinanceScrollBehavior extends MaterialScrollBehavior {
  const FinanceScrollBehavior();

  bool _usesBounce(BuildContext context) =>
      !MediaQuery.disableAnimationsOf(context) &&
      (getPlatform(context) == TargetPlatform.android ||
          getPlatform(context) == TargetPlatform.iOS);

  @override
  ScrollPhysics getScrollPhysics(BuildContext context) =>
      screenshotScrollPhysics(
        context,
        _usesBounce(context)
            ? const BouncingScrollPhysics(
                parent: AlwaysScrollableScrollPhysics(),
              )
            : const ClampingScrollPhysics(),
      );

  @override
  Widget buildOverscrollIndicator(
    BuildContext context,
    Widget child,
    ScrollableDetails details,
  ) => child;
}

const _months = [
  'Jan',
  'Feb',
  'Mar',
  'Apr',
  'May',
  'Jun',
  'Jul',
  'Aug',
  'Sep',
  'Oct',
  'Nov',
  'Dec',
];

String monthShort(int month) => _months[(month - 1) % 12];
String monthYear(DateTime d) => '${monthShort(d.month)} ${d.year}';
String dayMonth(DateTime d) => '${d.day} ${monthShort(d.month)}';

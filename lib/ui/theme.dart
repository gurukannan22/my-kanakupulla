import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter/cupertino.dart' show CupertinoThemeData;
import 'package:google_fonts/google_fonts.dart';

export '../domain/money.dart' show money;
import 'common/control_animation.dart';
import 'common/press_scale.dart';
import 'common/screenshot_gesture_guard.dart';

/// Use platform fonts by default, avoiding a first-launch font download.
bool kUseGoogleFonts = false;

/// A soft background/foreground pair used for icon squares and tiles.
class Tone {
  const Tone(this.bg, this.fg);
  final Color bg, fg;
}

/// Design tokens: grouped neutrals, emerald accents, and tabular figures.
abstract final class K {
  /// True while the light palette is in use. Set by [buildTheme].
  static bool light = false;

  static Color get canvas =>
      light ? const Color(0xfff4f6fa) : const Color(0xff0e1014);
  static Color get surface =>
      light ? const Color(0xffffffff) : const Color(0xff191c22);
  static Color get appBar =>
      light ? const Color(0xfff4f6fa) : const Color(0xff0e1014);
  static Color get text =>
      light ? const Color(0xff14171f) : const Color(0xfff1f3f7);
  static Color get muted =>
      light ? const Color(0xff5a6070) : const Color(0xffa3a9b6);
  static Color get faint =>
      light ? const Color(0xff6f7584) : const Color(0xff8b92a0);
  static Color get green =>
      light ? const Color(0xff2a62d8) : const Color(0xff85aef6);
  static Color get button =>
      light ? const Color(0xff2f68e0) : const Color(0xff4a7cec);
  static Color get navy =>
      light ? const Color(0xffe3ebfd) : const Color(0xff1d2a49);
  static Color get positive =>
      light ? const Color(0xff1e8a47) : const Color(0xff4cc26f);
  static Color get border =>
      light ? const Color(0xffe6e9f0) : const Color(0xff282c35);
  static Color get divider =>
      light ? const Color(0xffedeff4) : const Color(0xff23272f);
  static Color get sageBg =>
      light ? const Color(0xffe6f4ea) : const Color(0xff1f2a22);
  static Color get soft =>
      light ? const Color(0xfff1f3f8) : const Color(0xff22262e);
  static Color get hover =>
      light ? const Color(0xffe8ebf2) : const Color(0xff2a2f39);
  static Color get eyebrowColor =>
      light ? const Color(0xff656b7a) : const Color(0xff9aa0ae);
  static Color get accentDot =>
      light ? const Color(0xff2f68e0) : const Color(0xff6f9df5);
  static Color get destructive =>
      light ? const Color(0xffd32f2f) : const Color(0xffef5b5b);
  static Color get netWorth =>
      light ? const Color(0xffe3ebfd) : const Color(0xff1d2a49);
  static Color get navActive =>
      light ? const Color(0xff2f68e0) : const Color(0xff7ea8f8);
  static Color get navInactive =>
      light ? const Color(0xff666c7b) : const Color(0xff959cab);
  static Color get expense =>
      light ? const Color(0xffd36a1c) : const Color(0xffe8833a);
  static Color get income =>
      light ? const Color(0xff2e8b57) : const Color(0xff3fa66a);
  static Color get transfer =>
      light ? const Color(0xff3a6fc4) : const Color(0xff4a7fd4);

  /// Outline for chips, outlined buttons and inputs.
  static Color get outline =>
      light ? const Color(0xffcfd4df) : const Color(0xff434956);

  /// Empty part of progress bars and meters.
  static Color get track =>
      light ? const Color(0xffe4e8f0) : const Color(0xff2e333d);

  /// Navigation bar, menus and anything that floats over the page.
  static Color get raised =>
      light ? const Color(0xffffffff) : const Color(0xff20242c);

  /// Soft depth under cards. Dark surfaces separate by tone instead.
  static List<BoxShadow> get cardShadow => light
      ? const [
          BoxShadow(
            color: Color(0x0a1b2a4e),
            blurRadius: 14,
            offset: Offset(0, 4),
          ),
          BoxShadow(
            color: Color(0x081b2a4e),
            blurRadius: 2,
            offset: Offset(0, 1),
          ),
        ]
      : const [];

  /// Picks [dark] or [lightValue] for one-off colours outside the palette.
  static Color pick(Color dark, Color lightValue) => light ? lightValue : dark;

  static Color get keypad =>
      light ? const Color(0xffe8ebf2) : const Color(0xff22262e);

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
      ? const Tone(Color(0xffe6eefb), Color(0xff2f5fb3))
      : const Tone(Color(0xff1e2a40), Color(0xffa9c4f2));
  static Tone get noticeWarn => light
      ? const Tone(Color(0xfffdf1dc), Color(0xff8a5a10))
      : const Tone(Color(0xff3a2e1a), Color(0xfff0c27a));

  static const pad = 16.0;

  /// Corner radius scale. Cards use [radius]; pick the nearest step instead of
  /// a one-off value so surfaces read as one family.
  static const rBar = 3.0;
  static const rXs = 6.0;
  static const rSm = 12.0;
  static const rMd = 18.0;
  static const rLg = 22.0;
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

  static TextStyle _s(
    double size,
    FontWeight weight, {
    double height = 1.35,
    double tracking = 0,
    Color? color,
  }) => TextStyle(
    fontSize: size,
    fontWeight: weight,
    height: height,
    letterSpacing: tracking,
    color: color ?? text,
    fontFeatures: const [FontFeature.tabularFigures()],
  );

  static TextStyle get h1 =>
      _s(32, FontWeight.w700, height: 1.12, tracking: -.9);
  static TextStyle get h2 =>
      _s(21, FontWeight.w700, height: 1.2, tracking: -.4);
  static TextStyle get h3 =>
      _s(15.5, FontWeight.w600, height: 1.25, tracking: -.2);
  static TextStyle get title => _s(15, FontWeight.w600, tracking: -.1);
  static TextStyle get body =>
      _s(14, FontWeight.w400, height: 1.45, color: muted);
  static TextStyle get bodyStrong => _s(14, FontWeight.w600);
  static TextStyle get small => _s(12, FontWeight.w400, color: muted);
  static TextStyle get label => _s(12, FontWeight.w500, color: muted);
  static TextStyle get eyebrow =>
      _s(11, FontWeight.w700, tracking: 1.6, color: eyebrowColor);
  static TextStyle get amount => _s(15, FontWeight.w600, tracking: -.2);
  static TextStyle get metric =>
      _s(24, FontWeight.w600, height: 1.1, tracking: -.6);
  static TextStyle get hero =>
      _s(40, FontWeight.w600, height: 1.04, tracking: -1.3);
}

TextTheme _textTheme(TextTheme base) => kUseGoogleFonts
    ? base.apply(fontFamily: GoogleFonts.dmSans().fontFamily)
    : base;

ThemeData buildTheme([Brightness brightness = Brightness.dark]) {
  K.light = brightness == Brightness.light;
  final dark = !K.light;
  final base = ThemeData(
    useMaterial3: true,
    brightness: brightness,
    colorScheme: ColorScheme.fromSeed(
      seedColor: K.button,
      brightness: brightness,
      primary: K.button,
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
    cupertinoOverrideTheme: CupertinoThemeData(primaryColor: K.button),
  );
  final buttonShape = RoundedRectangleBorder(
    borderRadius: BorderRadius.circular(K.rSm),
  );
  const buttonText = TextStyle(fontSize: 14, fontWeight: FontWeight.w600);
  OutlineInputBorder field(Color c, [double w = 1]) => OutlineInputBorder(
    borderRadius: BorderRadius.circular(K.rSm),
    borderSide: BorderSide(color: c, width: w),
  );
  return base.copyWith(
    textTheme: _textTheme(base.textTheme)
        .apply(bodyColor: K.text, displayColor: K.text),
    appBarTheme: AppBarTheme(
      backgroundColor: K.appBar,
      foregroundColor: K.text,
      surfaceTintColor: Colors.transparent,
      systemOverlayStyle: dark
          ? SystemUiOverlayStyle.light
          : SystemUiOverlayStyle.dark,
      elevation: 0,
      scrolledUnderElevation: 0,
      titleTextStyle: K.h2.copyWith(fontWeight: FontWeight.w600),
    ),
    navigationBarTheme: NavigationBarThemeData(
      height: 68,
      backgroundColor: K.light ? K.surface : const Color(0xff14171c),
      surfaceTintColor: Colors.transparent,
      indicatorColor: K.navy,
      labelBehavior: NavigationDestinationLabelBehavior.alwaysShow,
      iconTheme: WidgetStateProperty.resolveWith(
        (s) => IconThemeData(
          color: s.contains(WidgetState.selected) ? K.navActive : K.navInactive,
          size: 24,
        ),
      ),
      labelTextStyle: WidgetStateProperty.resolveWith(
        (s) => TextStyle(
          fontSize: 11.5,
          fontWeight: s.contains(WidgetState.selected)
              ? FontWeight.w600
              : FontWeight.w500,
          color: s.contains(WidgetState.selected) ? K.navActive : K.navInactive,
        ),
      ),
    ),
    filledButtonTheme: FilledButtonThemeData(
      style: FilledButton.styleFrom(
        backgroundColor: K.button,
        foregroundColor: Colors.white,
        minimumSize: const Size(0, 48),
        textStyle: buttonText,
        shape: buttonShape,
        foregroundBuilder: pressLabelBuilder,
      ),
    ),
    outlinedButtonTheme: OutlinedButtonThemeData(
      style: OutlinedButton.styleFrom(
        foregroundColor: K.text,
        backgroundColor: Colors.transparent,
        minimumSize: const Size(0, 48),
        side: BorderSide(color: K.outline),
        textStyle: buttonText,
        shape: buttonShape,
        foregroundBuilder: pressLabelBuilder,
      ),
    ),
    textButtonTheme: TextButtonThemeData(
      style: TextButton.styleFrom(
        foregroundColor: K.green,
        textStyle: buttonText,
        shape: buttonShape,
        foregroundBuilder: pressLabelBuilder,
      ),
    ),
    iconButtonTheme: const IconButtonThemeData(
      style: ButtonStyle(foregroundBuilder: pressIconBuilder),
    ),
    inputDecorationTheme: InputDecorationTheme(
      errorMaxLines: 3,
      helperMaxLines: 3,
      filled: true,
      fillColor: K.soft,
      labelStyle: K.label,
      hintStyle: K.label,
      border: field(K.border),
      enabledBorder: field(K.outline),
      focusedBorder: field(K.green, 1.5),
      errorBorder: field(K.destructive),
      contentPadding: const EdgeInsets.symmetric(horizontal: 14, vertical: 14),
    ),
    switchTheme: SwitchThemeData(
      thumbColor: WidgetStateProperty.resolveWith(
        (s) => s.contains(WidgetState.selected) ? Colors.white : K.navInactive,
      ),
      trackColor: WidgetStateProperty.resolveWith(
        (s) => s.contains(WidgetState.selected) ? K.button : K.hover,
      ),
      trackOutlineColor: WidgetStatePropertyAll(K.border),
    ),
    dividerTheme: DividerThemeData(color: K.divider, space: 1),
    drawerTheme: DrawerThemeData(
      backgroundColor: K.surface,
      surfaceTintColor: Colors.transparent,
      shape: const RoundedRectangleBorder(),
      width: 300,
    ),
    tabBarTheme: TabBarThemeData(
      labelColor: K.text,
      unselectedLabelColor: K.muted,
      indicatorColor: K.button,
      indicatorSize: TabBarIndicatorSize.label,
      indicatorAnimation: TabIndicatorAnimation.elastic,
      indicator: UnderlineTabIndicator(
        borderSide: BorderSide(color: K.button, width: 3),
        borderRadius: const BorderRadius.vertical(top: Radius.circular(K.rBar)),
      ),
      splashBorderRadius: BorderRadius.circular(K.rSm),
      dividerColor: Colors.transparent,
      labelStyle: const TextStyle(fontSize: 14, fontWeight: FontWeight.w600),
      unselectedLabelStyle: const TextStyle(
        fontSize: 14,
        fontWeight: FontWeight.w500,
      ),
    ),
    floatingActionButtonTheme: FloatingActionButtonThemeData(
      backgroundColor: K.button,
      foregroundColor: Colors.white,
      elevation: 3,
      highlightElevation: 1,
      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(K.rLg)),
    ),
    popupMenuTheme: PopupMenuThemeData(
      color: K.raised,
      surfaceTintColor: Colors.transparent,
      elevation: 6,
      shadowColor: const Color(0x401b2a4e),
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
      backgroundColor: K.surface,
      surfaceTintColor: Colors.transparent,
      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(K.rXl)),
    ),
    snackBarTheme: SnackBarThemeData(
      behavior: SnackBarBehavior.floating,
      backgroundColor: dark ? const Color(0xff2b303a) : const Color(0xff1f2430),
      contentTextStyle: const TextStyle(color: Color(0xfff2f2f2)),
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

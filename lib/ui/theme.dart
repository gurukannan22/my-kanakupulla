import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter/cupertino.dart' show CupertinoThemeData;
import 'package:google_fonts/google_fonts.dart';

import '../domain/money.dart';

/// Use platform fonts by default, avoiding a first-launch font download.
bool kUseGoogleFonts = false;

/// A soft background/foreground pair used for icon squares and tiles.
class Tone {
  const Tone(this.bg, this.fg);
  final Color bg, fg;
}

/// Design tokens: grouped neutrals, emerald accents, and tabular figures.
abstract final class K {
  static const canvas = Color(0xfff2f2f7);
  static const surface = Color(0xffffffff);
  static const glassFill = Color(0xc7ffffff);
  static const glassRim = Color(0xe6ffffff);
  static const text = Color(0xff131c18);
  static const muted = Color(0xff5a6860);
  static const faint = Color(0xff5e6c64);
  static const green = Color(0xff1c5f42);
  static const button = Color(0xff1d6445);
  static const positive = Color(0xff267349);
  static const border = Color(0xffdfdfe7);
  static const divider = Color(0xffe6e6ec);
  static const sageBg = Color(0xffe9f2eb);
  static const soft = Color(0xfff8f8fa);
  static const hover = Color(0xffe7e7ed);
  static const eyebrowColor = Color(0xff526558);
  static const accentDot = Color(0xff5c946b);
  static const destructive = Color(0xffb53d38);
  static const netWorth = Color(0xff194735);
  static const navActive = Color(0xff1d6445);
  static const navInactive = Color(0xff5b6961);

  static const sage = Tone(Color(0xffeaf3ec), Color(0xff2d6245));
  static const peach = Tone(Color(0xfffaf0e6), Color(0xff8a552f));
  static const lilac = Tone(Color(0xfff2edf8), Color(0xff6b5085));
  static const blue = Tone(Color(0xffeaf1f8), Color(0xff4a7299));
  static const sand = Tone(Color(0xfff6f0e1), Color(0xff79602b));

  static const badgeGreen = Tone(Color(0xffe6f4ea), Color(0xff256442));
  static const badgeAmber = Tone(Color(0xfffcf1dc), Color(0xff8b5a27));
  static const badgeRed = Tone(Color(0xfffdeceb), Color(0xffa73e3e));

  static const notice = Tone(Color(0xffeaf2ec), Color(0xff42614d));
  static const noticeWarn = Tone(Color(0xfffcf3e3), Color(0xff78552b));

  static const pad = 18.0;
  static const radius = 18.0;

  static TextStyle _s(
    double size,
    FontWeight weight, {
    double height = 1.35,
    double tracking = 0,
    Color color = text,
  }) => TextStyle(
    fontSize: size,
    fontWeight: weight,
    height: height,
    letterSpacing: tracking,
    color: color,
    fontFeatures: const [FontFeature.tabularFigures()],
  );

  static final h1 = _s(32, FontWeight.w700, height: 1.12, tracking: -.9);
  static final h2 = _s(21, FontWeight.w700, height: 1.2, tracking: -.4);
  static final h3 = _s(15.5, FontWeight.w600, height: 1.25, tracking: -.2);
  static final title = _s(15, FontWeight.w600, tracking: -.1);
  static final body = _s(14, FontWeight.w400, height: 1.45, color: muted);
  static final bodyStrong = _s(14, FontWeight.w600);
  static final small = _s(12, FontWeight.w400, color: muted);
  static final label = _s(12, FontWeight.w500, color: muted);
  static final eyebrow = _s(
    11,
    FontWeight.w700,
    tracking: 1.6,
    color: eyebrowColor,
  );
  static final amount = _s(15, FontWeight.w600, tracking: -.2);
  static final metric = _s(24, FontWeight.w600, height: 1.1, tracking: -.6);
  static final hero = _s(
    40,
    FontWeight.w600,
    height: 1.04,
    tracking: -1.3,
    color: Colors.white,
  );
}

TextTheme _textTheme(TextTheme base) => kUseGoogleFonts
    ? base.apply(fontFamily: GoogleFonts.dmSans().fontFamily)
    : base;

ThemeData buildTheme() {
  final base = ThemeData(
    useMaterial3: true,
    colorScheme: ColorScheme.fromSeed(
      seedColor: K.green,
      primary: K.button,
      surface: K.surface,
      onSurface: K.text,
      error: K.destructive,
    ),
    scaffoldBackgroundColor: K.canvas,
    cupertinoOverrideTheme: const CupertinoThemeData(primaryColor: K.button),
  );
  final buttonShape = RoundedRectangleBorder(
    borderRadius: BorderRadius.circular(99),
  );
  const buttonText = TextStyle(fontSize: 14, fontWeight: FontWeight.w600);
  OutlineInputBorder field(Color c, [double w = 1]) => OutlineInputBorder(
    borderRadius: BorderRadius.circular(13),
    borderSide: BorderSide(color: c, width: w),
  );
  return base.copyWith(
    textTheme: _textTheme(base.textTheme)
        .apply(bodyColor: K.text, displayColor: K.text),
    appBarTheme: AppBarTheme(
      backgroundColor: K.canvas,
      foregroundColor: K.text,
      surfaceTintColor: Colors.transparent,
      systemOverlayStyle: SystemUiOverlayStyle.dark,
      elevation: 0,
      scrolledUnderElevation: 0,
      titleTextStyle: K.h3,
    ),
    filledButtonTheme: FilledButtonThemeData(
      style: FilledButton.styleFrom(
        backgroundColor: K.button,
        foregroundColor: Colors.white,
        minimumSize: const Size(0, 48),
        textStyle: buttonText,
        shape: buttonShape,
      ),
    ),
    outlinedButtonTheme: OutlinedButtonThemeData(
      style: OutlinedButton.styleFrom(
        foregroundColor: K.text,
        backgroundColor: K.surface,
        minimumSize: const Size(0, 48),
        side: const BorderSide(color: Color(0xffdce3d8)),
        textStyle: buttonText,
        shape: buttonShape,
      ),
    ),
    textButtonTheme: TextButtonThemeData(
      style: TextButton.styleFrom(
        foregroundColor: K.green,
        textStyle: buttonText,
        shape: buttonShape,
      ),
    ),
    inputDecorationTheme: InputDecorationTheme(
      filled: true,
      fillColor: K.surface,
      labelStyle: K.label,
      hintStyle: K.label,
      border: field(K.border),
      enabledBorder: field(const Color(0xffdce3d8)),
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
      trackOutlineColor: const WidgetStatePropertyAll(K.border),
    ),
    dividerTheme: const DividerThemeData(color: K.divider, space: 1),
    bottomSheetTheme: BottomSheetThemeData(
      backgroundColor: K.surface,
      surfaceTintColor: Colors.transparent,
      showDragHandle: true,
      dragHandleColor: const Color(0xffcfd8d1),
      dragHandleSize: const Size(38, 4.5),
      shape: const RoundedRectangleBorder(
        borderRadius: BorderRadius.vertical(top: Radius.circular(32)),
      ),
    ),
    dialogTheme: DialogThemeData(
      backgroundColor: K.surface,
      surfaceTintColor: Colors.transparent,
      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(28)),
    ),
    snackBarTheme: SnackBarThemeData(
      behavior: SnackBarBehavior.floating,
      backgroundColor: const Color(0xff17221c).withValues(alpha: 0.94),
      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(18)),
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
  ScrollPhysics getScrollPhysics(BuildContext context) => _usesBounce(context)
      ? const BouncingScrollPhysics(parent: AlwaysScrollableScrollPhysics())
      : const ClampingScrollPhysics();

  @override
  Widget buildOverscrollIndicator(
    BuildContext context,
    Widget child,
    ScrollableDetails details,
  ) => child;
}

/// Formats signed paise in the Indian numbering system, e.g. ₹1,48,200.50.
String money(int paise, {bool showPaise = false, bool signed = false}) {
  final negative = paise < 0;
  final digits = (paise.abs() ~/ 100).toString();
  final fraction = paise.abs() % 100;
  final sign = negative ? '−' : (signed && paise > 0 ? '+' : '');
  final paiseText = showPaise || fraction != 0
      ? '.${fraction.toString().padLeft(2, '0')}'
      : '';
  return '$sign₹${groupIndianDigits(digits)}$paiseText';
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

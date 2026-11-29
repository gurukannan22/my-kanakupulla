import 'package:flutter/material.dart';
import 'package:google_fonts/google_fonts.dart';

/// Tests switch this off so no font is fetched over the network.
bool kUseGoogleFonts = true;

/// A soft background/foreground pair used for icon squares and tiles.
class Tone {
  const Tone(this.bg, this.fg);
  final Color bg, fg;
}

/// Design tokens from the Figma Make concept "Kanakupulla Finance App"
/// (DM Sans, sage-green palette, bordered cards, no heavy shadows).
abstract final class K {
  static const canvas = Color(0xfff7f8f5);
  static const surface = Color(0xffffffff);
  static const text = Color(0xff202a25);
  static const muted = Color(0xff778078);
  static const faint = Color(0xff98a08f);
  static const green = Color(0xff245c43);
  static const button = Color(0xff285f45);
  static const positive = Color(0xff39734c);
  static const border = Color(0xffe7ebe3);
  static const divider = Color(0xfff0f2eb);
  static const sageBg = Color(0xffedf3e9);
  static const soft = Color(0xfff8f9f6);
  static const hover = Color(0xfff2f5ee);
  static const eyebrowColor = Color(0xff7b8979);
  static const accentDot = Color(0xff78965c);
  static const destructive = Color(0xffa44742);
  static const netWorth = Color(0xff244f3c);
  static const navActive = Color(0xff436638);
  static const navInactive = Color(0xff9aa38e);

  static const sage = Tone(Color(0xffedf2e7), Color(0xff57734d));
  static const peach = Tone(Color(0xfff8eadd), Color(0xffb18a66));
  static const lilac = Tone(Color(0xffefeaf4), Color(0xff9981aa));
  static const blue = Tone(Color(0xffe9eef4), Color(0xff7c91ac));
  static const sand = Tone(Color(0xfff4efdf), Color(0xffa9935f));

  static const badgeGreen = Tone(Color(0xffeaf2e7), Color(0xff46704c));
  static const badgeAmber = Tone(Color(0xfffaf0dc), Color(0xff8b5a27));
  static const badgeRed = Tone(Color(0xfffbeeed), Color(0xffa73e3e));

  static const notice = Tone(Color(0xffedf2e9), Color(0xff607357));
  static const noticeWarn = Tone(Color(0xfffbf2e3), Color(0xff856338));

  static const pad = 18.0;
  static const radius = 14.0;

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

  static final h1 = _s(27, FontWeight.w600, height: 1.15, tracking: -.6);
  static final h2 = _s(19, FontWeight.w600, height: 1.2, tracking: -.3);
  static final h3 = _s(15.5, FontWeight.w600, height: 1.25);
  static final title = _s(14, FontWeight(550));
  static final body = _s(14, FontWeight.w400, height: 1.45, color: muted);
  static final bodyStrong = _s(14, FontWeight.w500);
  static final small = _s(11.5, FontWeight.w400, color: faint);
  static final label = _s(12, FontWeight.w500, color: muted);
  static final eyebrow = _s(
    10.5,
    FontWeight(650),
    tracking: 1.7,
    color: eyebrowColor,
  );
  static final amount = _s(15, FontWeight(550));
  static final metric = _s(23, FontWeight(550), height: 1.1, tracking: -.4);
  static final hero = _s(
    38,
    FontWeight.w500,
    height: 1.05,
    tracking: -1,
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
  );
  final buttonShape = RoundedRectangleBorder(
    borderRadius: BorderRadius.circular(9),
  );
  const buttonText = TextStyle(fontSize: 14, fontWeight: FontWeight.w600);
  OutlineInputBorder field(Color c, [double w = 1]) => OutlineInputBorder(
    borderRadius: BorderRadius.circular(9),
    borderSide: BorderSide(color: c, width: w),
  );
  return base.copyWith(
    textTheme: _textTheme(base.textTheme)
        .apply(bodyColor: K.text, displayColor: K.text),
    appBarTheme: AppBarTheme(
      backgroundColor: K.canvas,
      foregroundColor: K.text,
      surfaceTintColor: Colors.transparent,
      elevation: 0,
      scrolledUnderElevation: 0,
      titleTextStyle: K.h3,
    ),
    filledButtonTheme: FilledButtonThemeData(
      style: FilledButton.styleFrom(
        backgroundColor: K.button,
        foregroundColor: Colors.white,
        minimumSize: const Size(0, 46),
        textStyle: buttonText,
        shape: buttonShape,
      ),
    ),
    outlinedButtonTheme: OutlinedButtonThemeData(
      style: OutlinedButton.styleFrom(
        foregroundColor: K.text,
        backgroundColor: K.surface,
        minimumSize: const Size(0, 46),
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
      hintStyle: K.label.copyWith(color: K.faint),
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
    bottomSheetTheme: const BottomSheetThemeData(
      backgroundColor: K.canvas,
      surfaceTintColor: Colors.transparent,
      showDragHandle: true,
      dragHandleColor: Color(0xffd5ddcd),
      dragHandleSize: Size(32, 4),
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.vertical(top: Radius.circular(20)),
      ),
    ),
    dialogTheme: DialogThemeData(
      backgroundColor: K.surface,
      surfaceTintColor: Colors.transparent,
      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(16)),
    ),
    snackBarTheme: SnackBarThemeData(
      behavior: SnackBarBehavior.floating,
      backgroundColor: K.text,
      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(10)),
    ),
  );
}

/// Formats signed paise in the Indian numbering system, e.g. ₹1,48,200.50.
String money(int paise, {bool showPaise = false, bool signed = false}) {
  final negative = paise < 0;
  final digits = (paise.abs() ~/ 100).toString();
  final last = digits.length > 3 ? digits.substring(digits.length - 3) : digits;
  var prefix = digits.length > 3 ? digits.substring(0, digits.length - 3) : '';
  final groups = <String>[];
  while (prefix.length > 2) {
    groups.insert(0, prefix.substring(prefix.length - 2));
    prefix = prefix.substring(0, prefix.length - 2);
  }
  if (prefix.isNotEmpty) groups.insert(0, prefix);
  final fraction = paise.abs() % 100;
  final sign = negative ? '−' : (signed && paise > 0 ? '+' : '');
  final paiseText = showPaise || fraction != 0
      ? '.${fraction.toString().padLeft(2, '0')}'
      : '';
  return '$sign₹${groups.isEmpty ? '' : '${groups.join(',')},'}$last$paiseText';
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

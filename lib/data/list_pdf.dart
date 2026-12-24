import 'dart:convert';
import 'dart:io';

import 'package:flutter/services.dart';
import 'package:pdf/pdf.dart';
import 'package:pdf/widgets.dart' as pw;

import '../domain/list_pdf_model.dart';
import '../domain/money.dart';

class PdfFontSet {
  const PdfFontSet({
    required this.regular,
    required this.bold,
    required this.tamilRegular,
    required this.tamilBold,
  });

  final pw.Font regular;
  final pw.Font bold;
  final pw.Font tamilRegular;
  final pw.Font tamilBold;
}

Future<ByteData> _loadAsset(String assetPath) async {
  try {
    return await rootBundle.load(assetPath);
  } catch (_) {
    final file = File(assetPath);
    if (!file.existsSync()) rethrow;
    final bytes = await file.readAsBytes();
    return ByteData.sublistView(bytes);
  }
}

Future<PdfFontSet> loadReportFonts() async {
  final regData = await _loadAsset('assets/fonts/NotoSans-Regular.ttf');
  final boldData = await _loadAsset('assets/fonts/NotoSans-Bold.ttf');
  final taRegData = await _loadAsset('assets/fonts/NotoSansTamil-Regular.ttf');
  final taBoldData = await _loadAsset('assets/fonts/NotoSansTamil-Bold.ttf');
  return PdfFontSet(
    regular: pw.Font.ttf(regData),
    bold: pw.Font.ttf(boldData),
    tamilRegular: pw.Font.ttf(taRegData),
    tamilBold: pw.Font.ttf(taBoldData),
  );
}

Future<String?> _loadAssetString(String assetPath) async {
  try {
    final data = await _loadAsset(assetPath);
    return utf8.decode(data.buffer.asUint8List());
  } catch (_) {
    return null;
  }
}

/// Softens `assets/brand/logo_mark.svg` into an opaque light tint blended
/// over white so PDF viewers without full alpha-group compositing still render
/// a crisp, subtle watermark behind page content.
String _softWatermarkSvg(String rawSvg) => rawSvg
    .replaceAll('#245c43', '#edf2ef')
    .replaceAll('#79a26b', '#eff4ee')
    .replaceAll('#b2c29c', '#f2f6ef')
    .replaceAll('#92aa70', '#eff4ee');

Future<Uint8List?> _loadBrandLogoPng() async {
  try {
    final data = await _loadAsset('assets/brand/logo.png');
    return data.buffer.asUint8List();
  } catch (_) {
    return null;
  }
}

// Canonical BrandAssets (`lib/ui/common/brand.dart`) & K palette (`lib/ui/theme.dart`).
const _brandTile = PdfColor.fromInt(0xff245c43);
const _brandDot = PdfColor.fromInt(0xff92aa70);
const _brandLight = PdfColor.fromInt(0xffc9dbb0);
const _brandTint = PdfColor.fromInt(0xffeef4ec);
const _brandBorder = PdfColor.fromInt(0xffcfe0d5);
const _ink = PdfColor.fromInt(0xff1b1d21);
const _muted = PdfColor.fromInt(0xff5f6368);
const _faint = PdfColor.fromInt(0xff74787e);
const _surface = PdfColor.fromInt(0xfff5f7f6);
const _rowAlt = PdfColor.fromInt(0xfff9fbfa);
const _divider = PdfColor.fromInt(0xffe1e5e3);
const _positive = PdfColor.fromInt(0xff1e8a47);
const _positiveBg = PdfColor.fromInt(0xffe6f4ea);
const _negative = PdfColor.fromInt(0xffd32f2f);
const _negativeBg = PdfColor.fromInt(0xfffde7e7);
const _amberInk = PdfColor.fromInt(0xff8f5a00);
const _amberBg = PdfColor.fromInt(0xfffdf1dc);
const _blueInk = PdfColor.fromInt(0xff2f5fb3);
const _blueBg = PdfColor.fromInt(0xffe6eefb);
const _lilacInk = PdfColor.fromInt(0xff6a46b8);
const _lilacBg = PdfColor.fromInt(0xffefe8fb);

// Keep PDF rounded-corner radii strictly bounded below half box height:
// `package:pdf`'s `drawRRect` does not clamp oversized radii (like 999).
pw.BorderRadius _radius(double r) => pw.BorderRadius.all(pw.Radius.circular(r));

Future<Uint8List> buildSplitListPdfBytes(
  ListPdfReport report, {
  PdfFontSet? fonts,
  Uint8List? logoBytes,
}) async {
  final fontSet = fonts ?? await loadReportFonts();
  final svgLogo = logoBytes == null
      ? await _loadAssetString('assets/brand/logo.svg')
      : null;
  final rawWatermark = await _loadAssetString('assets/brand/logo_mark.svg');
  final watermarkSvg = rawWatermark == null
      ? null
      : _softWatermarkSvg(rawWatermark);
  final pngLogo =
      logoBytes ?? (svgLogo == null ? await _loadBrandLogoPng() : null);

  final doc = pw.Document(
    title: report.title,
    author: 'Kanakupulla',
    creator: 'Kanakupulla',
  );

  final baseStyle = pw.TextStyle(
    font: fontSet.regular,
    fontFallback: [fontSet.tamilRegular],
    fontSize: 9.2,
    color: _ink,
    lineSpacing: 1.4,
  );
  final boldStyle = pw.TextStyle(
    font: fontSet.bold,
    fontFallback: [fontSet.tamilBold, fontSet.tamilRegular],
    fontSize: 9.2,
    fontWeight: pw.FontWeight.bold,
    color: _ink,
    lineSpacing: 1.4,
  );
  final smallMuted = baseStyle.copyWith(fontSize: 8, color: _muted);
  final eyebrowStyle = boldStyle.copyWith(
    fontSize: 7.4,
    color: _faint,
    letterSpacing: 1.1,
  );
  final numStyle = baseStyle.copyWith(fontSize: 9);
  final numBold = boldStyle.copyWith(fontSize: 9);

  final pendingPaise = report.transfers.fold<int>(
    0,
    (sum, t) => sum + t.amountPaise,
  );

  pw.Widget? brandEmblem() {
    if (svgLogo != null) {
      return pw.SvgImage(svg: svgLogo, width: 26, height: 26);
    }
    if (pngLogo != null) {
      return pw.Image(pw.MemoryImage(pngLogo), width: 26, height: 26);
    }
    return null;
  }

  final emblem = brandEmblem();

  doc.addPage(
    pw.MultiPage(
      pageTheme: pw.PageTheme(
        pageFormat: PdfPageFormat.a4,
        margin: const pw.EdgeInsets.fromLTRB(34, 30, 34, 34),
        theme: pw.ThemeData.withFont(
          base: fontSet.regular,
          bold: fontSet.bold,
          fontFallback: [fontSet.tamilRegular, fontSet.tamilBold],
        ),
        buildBackground: watermarkSvg == null
            ? null
            : (_) => pw.FullPage(
                ignoreMargins: true,
                child: pw.Center(
                  child: pw.SvgImage(
                    svg: watermarkSvg,
                    width: 380,
                    height: 380,
                  ),
                ),
              ),
      ),
      footer: (context) => pw.Container(
        margin: const pw.EdgeInsets.only(top: 10),
        padding: const pw.EdgeInsets.only(top: 8),
        decoration: const pw.BoxDecoration(
          border: pw.Border(top: pw.BorderSide(color: _divider, width: 0.7)),
        ),
        child: pw.Row(
          mainAxisAlignment: pw.MainAxisAlignment.spaceBetween,
          children: [
            pw.Row(
              children: [
                pw.Text(
                  'kanakupulla',
                  style: boldStyle.copyWith(fontSize: 8.2, color: _brandTile),
                ),
                pw.Text(
                  '.',
                  style: boldStyle.copyWith(fontSize: 8.8, color: _brandDot),
                ),
                pw.Text(
                  '  ·  Generated ${report.generatedText}',
                  style: smallMuted,
                ),
              ],
            ),
            pw.Text(
              'Page ${context.pageNumber} of ${context.pagesCount}',
              style: smallMuted,
            ),
          ],
        ),
      ),
      build: (context) => [
        // ── Top Masthead: Brand Logo + Wordmark + Status Pill ──────────────
        pw.Row(
          mainAxisAlignment: pw.MainAxisAlignment.spaceBetween,
          crossAxisAlignment: pw.CrossAxisAlignment.center,
          children: [
            pw.Row(
              crossAxisAlignment: pw.CrossAxisAlignment.center,
              children: [
                if (emblem != null) ...[emblem, pw.SizedBox(width: 9)],
                pw.Column(
                  crossAxisAlignment: pw.CrossAxisAlignment.start,
                  children: [
                    pw.Row(
                      crossAxisAlignment: pw.CrossAxisAlignment.end,
                      children: [
                        pw.Text(
                          'kanakupulla',
                          style: boldStyle.copyWith(
                            fontSize: 13.5,
                            color: _brandTile,
                            letterSpacing: -0.3,
                          ),
                        ),
                        pw.Text(
                          '.',
                          style: boldStyle.copyWith(
                            fontSize: 14.5,
                            color: _brandDot,
                          ),
                        ),
                      ],
                    ),
                    pw.Text('SPLIT STATEMENT', style: eyebrowStyle),
                  ],
                ),
              ],
            ),
            _statusBadge(
              report.statusLabel,
              isFinal: report.isFinal,
              boldStyle: boldStyle,
            ),
          ],
        ),
        pw.SizedBox(height: 10),
        pw.Row(
          children: [
            pw.Container(width: 44, height: 2, color: _brandTile),
            pw.Expanded(child: pw.Container(height: 0.7, color: _divider)),
          ],
        ),
        pw.SizedBox(height: 14),

        // ── Hero Banner Card ───────────────────────────────────────────────
        pw.Container(
          padding: const pw.EdgeInsets.all(14),
          decoration: pw.BoxDecoration(
            color: _surface,
            borderRadius: _radius(10),
            border: pw.Border.all(color: _divider, width: 0.7),
          ),
          child: pw.Column(
            crossAxisAlignment: pw.CrossAxisAlignment.start,
            children: [
              pw.Row(
                crossAxisAlignment: pw.CrossAxisAlignment.center,
                mainAxisAlignment: pw.MainAxisAlignment.spaceBetween,
                children: [
                  pw.Expanded(
                    child: pw.Padding(
                      padding: const pw.EdgeInsets.only(right: 12),
                      child: pw.Column(
                        crossAxisAlignment: pw.CrossAxisAlignment.start,
                        children: [
                          pw.Text(
                            report.title,
                            style: boldStyle.copyWith(
                              fontSize: 17.5,
                              color: _ink,
                            ),
                          ),
                          pw.SizedBox(height: 4),
                          pw.Text(
                            '${report.subtitle}  ·  ${report.dateRangeText}',
                            style: smallMuted.copyWith(fontSize: 8.5),
                          ),
                        ],
                      ),
                    ),
                  ),
                  pw.Container(
                    padding: const pw.EdgeInsets.symmetric(
                      horizontal: 14,
                      vertical: 10,
                    ),
                    decoration: pw.BoxDecoration(
                      color: _brandTile,
                      borderRadius: _radius(8),
                    ),
                    child: pw.Column(
                      crossAxisAlignment: pw.CrossAxisAlignment.end,
                      children: [
                        pw.Text(
                          'TOTAL SPENT',
                          style: boldStyle.copyWith(
                            fontSize: 7,
                            color: _brandLight,
                            letterSpacing: 0.9,
                          ),
                        ),
                        pw.SizedBox(height: 2),
                        pw.Text(
                          report.totalSpentText,
                          style: boldStyle.copyWith(
                            fontSize: 16,
                            color: PdfColors.white,
                          ),
                        ),
                      ],
                    ),
                  ),
                ],
              ),
              pw.SizedBox(height: 12),
              pw.Row(
                children: [
                  pw.Expanded(
                    child: _kpiTile(
                      label: 'MEMBERS',
                      value: '${report.members.length}',
                      boldStyle: boldStyle,
                      eyebrowStyle: eyebrowStyle,
                    ),
                  ),
                  pw.SizedBox(width: 8),
                  pw.Expanded(
                    child: _kpiTile(
                      label: 'ENTRIES',
                      value: '${report.entries.length}',
                      boldStyle: boldStyle,
                      eyebrowStyle: eyebrowStyle,
                    ),
                  ),
                  pw.SizedBox(width: 8),
                  pw.Expanded(
                    child: _kpiTile(
                      label: 'PENDING SETTLEMENT',
                      value: report.transfers.isEmpty
                          ? 'All settled'
                          : money(pendingPaise),
                      valueColor: report.transfers.isEmpty
                          ? _positive
                          : _brandTile,
                      boldStyle: boldStyle,
                      eyebrowStyle: eyebrowStyle,
                    ),
                  ),
                ],
              ),
              if (report.unassignedPayerCount > 0) ...[
                pw.SizedBox(height: 10),
                pw.Container(
                  width: double.infinity,
                  padding: const pw.EdgeInsets.symmetric(
                    horizontal: 10,
                    vertical: 6,
                  ),
                  decoration: pw.BoxDecoration(
                    color: _amberBg,
                    borderRadius: _radius(6),
                    border: pw.Border.all(
                      color: PdfColor.fromInt(0xffe8cc92),
                      width: 0.6,
                    ),
                  ),
                  child: pw.Text(
                    '${report.unassignedPayerCount} ${report.unassignedPayerCount == 1 ? 'entry still needs a payer' : 'entries still need a payer'} — totals omit unassigned entries.',
                    style: boldStyle.copyWith(fontSize: 8, color: _amberInk),
                  ),
                ),
              ],
            ],
          ),
        ),
        pw.SizedBox(height: 18),

        // ── Section 1: Settle up first ─────────────────────────────────────
        _sectionHeader(
          'SETTLE UP',
          rightText: report.transfers.isEmpty
              ? 'All settled'
              : '${report.transfers.length} ${report.transfers.length == 1 ? 'transfer' : 'transfers'}',
          eyebrowStyle: eyebrowStyle,
          smallMuted: smallMuted,
        ),
        pw.SizedBox(height: 7),
        if (report.transfers.isEmpty)
          pw.Container(
            width: double.infinity,
            padding: const pw.EdgeInsets.symmetric(
              horizontal: 12,
              vertical: 10,
            ),
            decoration: pw.BoxDecoration(
              color: _positiveBg,
              borderRadius: _radius(8),
              border: pw.Border.all(color: _brandBorder, width: 0.6),
            ),
            child: pw.Text(
              'All settled · ₹0 pending',
              style: boldStyle.copyWith(color: _positive),
            ),
          )
        else
          for (final t in report.transfers)
            pw.Container(
              padding: const pw.EdgeInsets.symmetric(
                horizontal: 12,
                vertical: 10,
              ),
              margin: const pw.EdgeInsets.only(bottom: 6),
              decoration: pw.BoxDecoration(
                color: PdfColors.white,
                border: pw.Border.all(color: _divider, width: 0.7),
                borderRadius: _radius(8),
              ),
              child: pw.Row(
                mainAxisAlignment: pw.MainAxisAlignment.spaceBetween,
                crossAxisAlignment: pw.CrossAxisAlignment.center,
                children: [
                  pw.Expanded(
                    child: pw.Column(
                      crossAxisAlignment: pw.CrossAxisAlignment.start,
                      children: [
                        pw.Wrap(
                          crossAxisAlignment: pw.WrapCrossAlignment.center,
                          spacing: 6,
                          runSpacing: 2,
                          children: [
                            pw.Text(t.fromLabel, style: boldStyle),
                            _arrowGlyph(_brandTile),
                            pw.Text(t.toLabel, style: boldStyle),
                          ],
                        ),
                        if (t.upiUri != null && t.upiId != null) ...[
                          pw.SizedBox(height: 4),
                          pw.UrlLink(
                            destination: t.upiUri!,
                            child: pw.Container(
                              padding: const pw.EdgeInsets.symmetric(
                                horizontal: 7,
                                vertical: 2.5,
                              ),
                              decoration: pw.BoxDecoration(
                                color: _blueBg,
                                borderRadius: _radius(4),
                              ),
                              child: pw.Text(
                                'Pay via UPI · ${t.upiId}',
                                style: boldStyle.copyWith(
                                  fontSize: 7.8,
                                  color: _blueInk,
                                ),
                              ),
                            ),
                          ),
                        ],
                      ],
                    ),
                  ),
                  pw.Container(
                    padding: const pw.EdgeInsets.symmetric(
                      horizontal: 10,
                      vertical: 5,
                    ),
                    decoration: pw.BoxDecoration(
                      color: _brandTint,
                      borderRadius: _radius(6),
                      border: pw.Border.all(color: _brandBorder, width: 0.6),
                    ),
                    child: pw.Text(
                      t.amountText,
                      style: numBold.copyWith(
                        color: _brandTile,
                        fontSize: 10.5,
                      ),
                    ),
                  ),
                ],
              ),
            ),
        pw.SizedBox(height: 16),

        // ── Section 2: Per-person summary ──────────────────────────────────
        _sectionHeader(
          'MEMBER SUMMARY',
          rightText: '${report.members.length} members',
          eyebrowStyle: eyebrowStyle,
          smallMuted: smallMuted,
        ),
        pw.SizedBox(height: 7),
        pw.Table(
          border: const pw.TableBorder(
            top: pw.BorderSide(color: _divider, width: 0.7),
            bottom: pw.BorderSide(color: _divider, width: 0.7),
            horizontalInside: pw.BorderSide(color: _divider, width: 0.5),
          ),
          columnWidths: const {
            0: pw.FlexColumnWidth(2.5),
            1: pw.FlexColumnWidth(1.2),
            2: pw.FlexColumnWidth(1.2),
            3: pw.FlexColumnWidth(1.2),
            4: pw.FlexColumnWidth(1.4),
          },
          children: [
            pw.TableRow(
              decoration: const pw.BoxDecoration(color: _surface),
              children: [
                _cell('Member', eyebrowStyle),
                _cell('Paid', eyebrowStyle, right: true),
                _cell('Share', eyebrowStyle, right: true),
                _cell('Settled', eyebrowStyle, right: true),
                _cell('Net balance', eyebrowStyle, right: true),
              ],
            ),
            for (var i = 0; i < report.members.length; i++)
              pw.TableRow(
                decoration: i.isOdd
                    ? const pw.BoxDecoration(color: _rowAlt)
                    : null,
                children: [
                  pw.Padding(
                    padding: const pw.EdgeInsets.symmetric(
                      horizontal: 8,
                      vertical: 7,
                    ),
                    child: pw.Wrap(
                      spacing: 4,
                      runSpacing: 3,
                      crossAxisAlignment: pw.WrapCrossAlignment.center,
                      children: [
                        pw.Text(
                          report.members[i].name,
                          style: boldStyle.copyWith(fontSize: 9),
                        ),
                        for (final tag in report.members[i].tags)
                          _memberTag(tag, boldStyle),
                      ],
                    ),
                  ),
                  _cell(report.members[i].paidText, numStyle, right: true),
                  _cell(report.members[i].shareText, numStyle, right: true),
                  _cell(report.members[i].settledText, numStyle, right: true),
                  pw.Padding(
                    padding: const pw.EdgeInsets.symmetric(
                      horizontal: 8,
                      vertical: 7,
                    ),
                    child: pw.Align(
                      alignment: pw.Alignment.centerRight,
                      child: pw.Container(
                        padding: report.members[i].netPaise == 0
                            ? pw.EdgeInsets.zero
                            : const pw.EdgeInsets.symmetric(
                                horizontal: 6,
                                vertical: 2,
                              ),
                        decoration: report.members[i].netPaise == 0
                            ? null
                            : pw.BoxDecoration(
                                color: report.members[i].netPaise > 0
                                    ? _positiveBg
                                    : _negativeBg,
                                borderRadius: _radius(4),
                              ),
                        child: pw.Text(
                          report.members[i].netText,
                          style: numBold.copyWith(
                            color: report.members[i].netPaise > 0
                                ? _positive
                                : report.members[i].netPaise < 0
                                ? _negative
                                : _muted,
                          ),
                          textAlign: pw.TextAlign.right,
                        ),
                      ),
                    ),
                  ),
                ],
              ),
          ],
        ),
        pw.SizedBox(height: 18),

        // ── Section 3: Entries & item breakdown ────────────────────────────
        _sectionHeader(
          'ENTRIES',
          rightText: '${report.entries.length} total',
          eyebrowStyle: eyebrowStyle,
          smallMuted: smallMuted,
        ),
        pw.SizedBox(height: 7),
        if (report.entries.isEmpty)
          pw.Text('No entries recorded.', style: smallMuted)
        else
          pw.Table(
            border: const pw.TableBorder(
              top: pw.BorderSide(color: _divider, width: 0.7),
              bottom: pw.BorderSide(color: _divider, width: 0.7),
              horizontalInside: pw.BorderSide(color: _divider, width: 0.5),
            ),
            columnWidths: const {
              0: pw.FlexColumnWidth(1.15),
              1: pw.FlexColumnWidth(2.75),
              2: pw.FlexColumnWidth(1.2),
              3: pw.FlexColumnWidth(1.1),
              4: pw.FlexColumnWidth(2.6),
            },
            children: [
              pw.TableRow(
                decoration: const pw.BoxDecoration(color: _surface),
                children: [
                  _cell('Date', eyebrowStyle),
                  _cell('Description', eyebrowStyle),
                  _cell('Paid by', eyebrowStyle),
                  _cell('Amount', eyebrowStyle, right: true),
                  _cell('Shares', eyebrowStyle),
                ],
              ),
              for (var i = 0; i < report.entries.length; i++)
                pw.TableRow(
                  decoration: i.isOdd
                      ? const pw.BoxDecoration(color: _rowAlt)
                      : null,
                  children: [
                    _cell(report.entries[i].dateText, smallMuted),
                    pw.Padding(
                      padding: const pw.EdgeInsets.symmetric(
                        horizontal: 8,
                        vertical: 7,
                      ),
                      child: pw.Column(
                        crossAxisAlignment: pw.CrossAxisAlignment.start,
                        children: [
                          pw.Text(
                            report.entries[i].isRefund
                                ? '${report.entries[i].title} (Refund)'
                                : report.entries[i].title,
                            style: boldStyle.copyWith(
                              fontSize: 8.8,
                              color: report.entries[i].isRefund
                                  ? _positive
                                  : _ink,
                            ),
                          ),
                          pw.Text(
                            report.entries[i].category,
                            style: smallMuted,
                          ),
                          if (report.entries[i].foreignDetail != null)
                            pw.Text(
                              report.entries[i].foreignDetail!,
                              style: smallMuted,
                            ),
                          for (final line in report.entries[i].itemDetails)
                            pw.Text(
                              '· $line',
                              style: smallMuted.copyWith(fontSize: 7.5),
                            ),
                        ],
                      ),
                    ),
                    _cell(
                      report.entries[i].payerName,
                      report.entries[i].needsPayer
                          ? boldStyle.copyWith(fontSize: 8.5, color: _amberInk)
                          : baseStyle.copyWith(fontSize: 8.5),
                    ),
                    _cell(
                      report.entries[i].inrText,
                      numBold.copyWith(
                        fontSize: 8.8,
                        color: report.entries[i].isRefund ? _positive : _ink,
                      ),
                      right: true,
                    ),
                    pw.Padding(
                      padding: const pw.EdgeInsets.symmetric(
                        horizontal: 8,
                        vertical: 7,
                      ),
                      child: pw.Column(
                        crossAxisAlignment: pw.CrossAxisAlignment.start,
                        children: [
                          for (final part in report.entries[i].sharesText.split(
                            ' · ',
                          ))
                            pw.Text(part, style: smallMuted),
                        ],
                      ),
                    ),
                  ],
                ),
            ],
          ),

        // ── Section 4: Payments recorded ───────────────────────────────────
        if (report.payments.isNotEmpty) ...[
          pw.SizedBox(height: 18),
          _sectionHeader(
            'PAYMENTS RECORDED',
            rightText: '${report.payments.length} total',
            eyebrowStyle: eyebrowStyle,
            smallMuted: smallMuted,
          ),
          pw.SizedBox(height: 7),
          pw.Table(
            border: const pw.TableBorder(
              top: pw.BorderSide(color: _divider, width: 0.7),
              bottom: pw.BorderSide(color: _divider, width: 0.7),
              horizontalInside: pw.BorderSide(color: _divider, width: 0.5),
            ),
            columnWidths: const {
              0: pw.FlexColumnWidth(1.2),
              1: pw.FlexColumnWidth(2.7),
              2: pw.FlexColumnWidth(1.3),
              3: pw.FlexColumnWidth(2.3),
            },
            children: [
              pw.TableRow(
                decoration: const pw.BoxDecoration(color: _surface),
                children: [
                  _cell('Date', eyebrowStyle),
                  _cell('Payment', eyebrowStyle),
                  _cell('Amount', eyebrowStyle, right: true),
                  _cell('Note', eyebrowStyle),
                ],
              ),
              for (var i = 0; i < report.payments.length; i++)
                pw.TableRow(
                  decoration: i.isOdd
                      ? const pw.BoxDecoration(color: _rowAlt)
                      : null,
                  children: [
                    _cell(report.payments[i].dateText, smallMuted),
                    pw.Padding(
                      padding: const pw.EdgeInsets.symmetric(
                        horizontal: 8,
                        vertical: 7,
                      ),
                      child: pw.Wrap(
                        crossAxisAlignment: pw.WrapCrossAlignment.center,
                        spacing: 5,
                        runSpacing: 2,
                        children: [
                          pw.Text(
                            report.payments[i].fromName,
                            style: baseStyle.copyWith(fontSize: 8.8),
                          ),
                          _arrowGlyph(_muted),
                          pw.Text(
                            report.payments[i].toName,
                            style: baseStyle.copyWith(fontSize: 8.8),
                          ),
                        ],
                      ),
                    ),
                    _cell(report.payments[i].amountText, numBold, right: true),
                    _cell(report.payments[i].note, smallMuted),
                  ],
                ),
            ],
          ),
        ],
      ],
    ),
  );

  return doc.save();
}

pw.Widget _statusBadge(
  String label, {
  required bool isFinal,
  required pw.TextStyle boldStyle,
}) => pw.Container(
  padding: const pw.EdgeInsets.symmetric(horizontal: 9, vertical: 4),
  decoration: pw.BoxDecoration(
    color: isFinal ? _positiveBg : _amberBg,
    borderRadius: _radius(6),
    border: pw.Border.all(
      color: isFinal ? _brandBorder : PdfColor.fromInt(0xffe8cc92),
      width: 0.6,
    ),
  ),
  child: pw.Text(
    label,
    style: boldStyle.copyWith(
      fontSize: 8.2,
      color: isFinal ? _positive : _amberInk,
    ),
  ),
);

pw.Widget _kpiTile({
  required String label,
  required String value,
  PdfColor? valueColor,
  required pw.TextStyle boldStyle,
  required pw.TextStyle eyebrowStyle,
}) => pw.Container(
  padding: const pw.EdgeInsets.symmetric(horizontal: 10, vertical: 7),
  decoration: pw.BoxDecoration(
    color: PdfColors.white,
    borderRadius: _radius(6),
    border: pw.Border.all(color: _divider, width: 0.6),
  ),
  child: pw.Column(
    crossAxisAlignment: pw.CrossAxisAlignment.start,
    children: [
      pw.Text(label, style: eyebrowStyle.copyWith(fontSize: 6.8)),
      pw.SizedBox(height: 2),
      pw.Text(
        value,
        style: boldStyle.copyWith(fontSize: 10.2, color: valueColor ?? _ink),
      ),
    ],
  ),
);

pw.Widget _sectionHeader(
  String title, {
  required String rightText,
  required pw.TextStyle eyebrowStyle,
  required pw.TextStyle smallMuted,
}) => pw.Row(
  mainAxisAlignment: pw.MainAxisAlignment.spaceBetween,
  crossAxisAlignment: pw.CrossAxisAlignment.center,
  children: [
    pw.Row(
      children: [
        pw.Container(
          width: 6,
          height: 6,
          decoration: const pw.BoxDecoration(
            color: _brandTile,
            shape: pw.BoxShape.circle,
          ),
        ),
        pw.SizedBox(width: 6),
        pw.Text(
          title,
          style: eyebrowStyle.copyWith(fontSize: 8.2, color: _brandTile),
        ),
      ],
    ),
    pw.Text(rightText, style: smallMuted),
  ],
);

pw.Widget _memberTag(String tag, pw.TextStyle boldStyle) {
  final isYou = tag == 'You';
  final isKitty = tag == 'Kitty';
  return pw.Container(
    padding: const pw.EdgeInsets.symmetric(horizontal: 5, vertical: 1.5),
    decoration: pw.BoxDecoration(
      color: isYou
          ? _blueBg
          : isKitty
          ? _lilacBg
          : _positiveBg,
      borderRadius: _radius(3.5),
    ),
    child: pw.Text(
      tag,
      style: boldStyle.copyWith(
        fontSize: 7.2,
        color: isYou
            ? _blueInk
            : isKitty
            ? _lilacInk
            : _positive,
      ),
    ),
  );
}

pw.Widget _cell(String text, pw.TextStyle style, {bool right = false}) =>
    pw.Padding(
      padding: const pw.EdgeInsets.symmetric(horizontal: 8, vertical: 7),
      child: pw.Text(
        text,
        style: style,
        textAlign: right ? pw.TextAlign.right : pw.TextAlign.left,
      ),
    );

pw.Widget _arrowGlyph(PdfColor color) => pw.CustomPaint(
  size: const PdfPoint(10, 7),
  painter: (canvas, size) {
    final midY = size.y / 2;
    canvas
      ..setStrokeColor(color)
      ..setLineWidth(1.1)
      ..setLineCap(PdfLineCap.round)
      ..setLineJoin(PdfLineJoin.round)
      ..moveTo(0.5, midY)
      ..lineTo(size.x - 1.2, midY)
      ..moveTo(size.x - 4.0, midY - 2.6)
      ..lineTo(size.x - 1.0, midY)
      ..lineTo(size.x - 4.0, midY + 2.6)
      ..strokePath();
  },
);

import 'dart:ui' as ui;

import 'package:flutter/material.dart';

import 'control_animation.dart';

import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../domain/card_catalogue.dart';
import '../../domain/finance_providers.dart';
import '../theme.dart';
import 'account_identity.dart' show TypeMarker;
import 'bank_logo.dart';
import 'picker_bottom_bar.dart';
import 'suggest_provider_sheet.dart';

const cardCatalogueAsset = 'assets/catalogue/credit_cards.json';

/// The bundled credit card list; empty when the asset cannot be read.
final cardCatalogueProvider = FutureProvider<CardCatalogue>((ref) async {
  try {
    return CardCatalogue.parse(await rootBundle.loadString(cardCatalogueAsset));
  } catch (_) {
    return CardCatalogue.empty;
  }
});

/// Lets the owner pick a known card; a chosen [bank] lists only its cards.
Future<CatalogueCard?> showCardCataloguePicker(
  BuildContext context, {
  String? bank,
}) => showModalBottomSheet<CatalogueCard>(
  context: context,
  sheetAnimationStyle: sheetStyleOf(context),
  isScrollControlled: true,
  useSafeArea: true,
  showDragHandle: true,
  builder: (_) => _CardCataloguePicker(bank: bank),
);

/// The card's face from the issuer's site rendered in landscape, or
/// [fallback] / bank logo without one. Transparent margins around the card
/// are trimmed, and portrait card faces turn 90° counter-clockwise, so every
/// thumbnail fills the same landscape card shape.
class CardArtwork extends StatefulWidget {
  const CardArtwork(
    this.card, {
    super.key,
    this.width = 56,
    this.radius,
    this.fit = BoxFit.contain,
    this.fallback,
    @visibleForTesting this.imageProvider,
  });

  final CatalogueCard card;
  final double width;
  final double? radius;
  final BoxFit fit;
  final Widget? fallback;
  final ImageProvider? imageProvider;

  /// Opaque bounds per image, as fractions of its size, found once per app run.
  static final _trims = <ImageProvider, Rect>{};

  @override
  State<CardArtwork> createState() => _CardArtworkState();
}

class _CardArtworkState extends State<CardArtwork> {
  ImageStream? _stream;
  ImageStreamListener? _listener;
  ui.Image? _image;
  Rect _trim = const Rect.fromLTRB(0, 0, 1, 1);
  bool _failed = false;

  ImageProvider? get _provider {
    if (widget.imageProvider != null) return widget.imageProvider;
    final url = widget.card.artworkUrl;
    return url == null ? null : NetworkImage(url);
  }

  @override
  void initState() {
    super.initState();
    _resolve();
  }

  @override
  void didUpdateWidget(CardArtwork old) {
    super.didUpdateWidget(old);
    if (old.card.artworkUrl != widget.card.artworkUrl ||
        old.imageProvider != widget.imageProvider) {
      _resolve();
    }
  }

  @override
  void dispose() {
    _clearStream();
    _image?.dispose();
    super.dispose();
  }

  void _clearStream() {
    if (_stream != null && _listener != null) {
      _stream!.removeListener(_listener!);
    }
    _stream = null;
    _listener = null;
  }

  void _resolve() {
    _clearStream();
    _image?.dispose();
    _image = null;
    _failed = false;
    final provider = _provider;
    _trim = CardArtwork._trims[provider] ?? const Rect.fromLTRB(0, 0, 1, 1);
    if (provider == null) return;
    final stream = provider.resolve(ImageConfiguration.empty);
    late final ImageStreamListener listener;
    listener = ImageStreamListener(
      (info, sync) {
        final image = info.image;
        void apply() {
          _image?.dispose();
          _image = image;
        }

        if (sync || !mounted) {
          apply();
        } else {
          setState(apply);
        }
        if (!CardArtwork._trims.containsKey(provider)) {
          _measure(provider, image.clone());
        }
      },
      onError: (_, _) {
        if (mounted) setState(() => _failed = true);
      },
    );
    _stream = stream;
    _listener = listener;
    stream.addListener(listener);
  }

  /// Finds the card inside any transparent padding the issuer's image has.
  Future<void> _measure(ImageProvider provider, ui.Image image) async {
    final w = image.width, h = image.height;
    final data = await image.toByteData();
    image.dispose();
    if (data == null || w == 0 || h == 0) return;
    bool opaque(int x, int y) => data.getUint8((y * w + x) * 4 + 3) > 16;
    bool rowHas(int y) {
      for (var x = 0; x < w; x += 2) {
        if (opaque(x, y)) return true;
      }
      return false;
    }

    bool colHas(int x, int top, int bottom) {
      for (var y = top; y < bottom; y += 2) {
        if (opaque(x, y)) return true;
      }
      return false;
    }

    var top = 0, bottom = h, left = 0, right = w;
    while (top < h && !rowHas(top)) {
      top++;
    }
    if (top == h) return;
    while (bottom > top && !rowHas(bottom - 1)) {
      bottom--;
    }
    while (left < w && !colHas(left, top, bottom)) {
      left++;
    }
    while (right > left && !colHas(right - 1, top, bottom)) {
      right--;
    }
    final trim = Rect.fromLTRB(left / w, top / h, right / w, bottom / h);
    CardArtwork._trims[provider] = trim;
    if (mounted && _provider == provider) setState(() => _trim = trim);
  }

  @override
  Widget build(BuildContext context) {
    final width = widget.width;
    final height = width * .63;
    final placeholder =
        widget.fallback ??
        SizedBox(
          width: width,
          height: height,
          child: Center(child: BankLogo(widget.card.bank, size: height * .8)),
        );
    final image = _image;
    if (_provider == null || _failed || image == null) return placeholder;

    final source = Rect.fromLTRB(
      _trim.left * image.width,
      _trim.top * image.height,
      _trim.right * image.width,
      _trim.bottom * image.height,
    );
    final portrait = source.height > source.width;
    final face = CustomPaint(
      size: portrait ? Size(height, width) : Size(width, height),
      painter: _ArtworkPainter(image, source, widget.fit),
    );
    return Semantics(
      image: true,
      label: '${widget.card.name} card',
      child: ClipRRect(
        borderRadius: BorderRadius.circular(widget.radius ?? width * .07),
        child: SizedBox(
          width: width,
          height: height,
          child: portrait ? RotatedBox(quarterTurns: 3, child: face) : face,
        ),
      ),
    );
  }
}

class _ArtworkPainter extends CustomPainter {
  const _ArtworkPainter(this.image, this.source, this.fit);
  final ui.Image image;
  final Rect source;
  final BoxFit fit;

  @override
  void paint(Canvas canvas, Size size) {
    final sizes = applyBoxFit(fit, source.size, size);
    final src = Alignment.center.inscribe(sizes.source, source);
    final dst = Alignment.center.inscribe(
      sizes.destination,
      Offset.zero & size,
    );
    canvas.drawImageRect(
      image,
      src,
      dst,
      Paint()
        ..filterQuality = FilterQuality.medium
        ..isAntiAlias = true,
    );
  }

  @override
  bool shouldRepaint(_ArtworkPainter old) =>
      old.image != image || old.source != source || old.fit != fit;
}

class _CardCataloguePicker extends ConsumerStatefulWidget {
  const _CardCataloguePicker({this.bank});
  final String? bank;

  @override
  ConsumerState<_CardCataloguePicker> createState() =>
      _CardCataloguePickerState();
}

class _CardCataloguePickerState extends ConsumerState<_CardCataloguePicker> {
  static const _allBanks = 'All';
  String _query = '';
  String _bank = _allBanks;

  @override
  Widget build(BuildContext context) {
    final bundled =
        ref.watch(cardCatalogueProvider).value ?? CardCatalogue.empty;
    final known = {for (final card in bundled.cards) providerKey(card.name)};
    final catalogue = CardCatalogue([
      ...bundled.cards,
      for (final card in ref.watch(sharedProvidersProvider).value ?? const [])
        if (card.kind == ProviderKind.card &&
            card.parent != null &&
            known.add(providerKey(card.name)))
          CatalogueCard(
            bank: card.parent!,
            name: card.name,
            artworkUrl: card.logoUrl,
          ),
    ]);
    final banks = [
      _allBanks,
      ...{for (final card in catalogue.cards) card.bank},
    ];
    final chosenBank = banks.contains(_bank) ? _bank : _allBanks;
    final fixedBank = widget.bank?.trim();
    final filterBank = fixedBank != null && fixedBank.isNotEmpty
        ? fixedBank
        : chosenBank == _allBanks
        ? null
        : chosenBank;
    final matches = catalogue.search(_query, bank: filterBank);
    final suggest = SuggestProviderButton(
      kind: ProviderKind.card,
      name: () => _query,
      parent: widget.bank,
    );
    return PickerSheetScaffold(
      heightFactor: 0.85,
      body: matches.isEmpty
          ? Center(
              child: SingleChildScrollView(
                padding: const EdgeInsets.all(K.s6),
                child: Column(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    Text(
                      switch (widget.bank?.trim()) {
                        final bank? when bank.isNotEmpty && _query.isEmpty =>
                          'No $bank cards listed yet. Type its name instead.',
                        _ => 'No matching card. Type its name instead.',
                      },
                      style: K.label,
                      textAlign: TextAlign.center,
                    ),
                    const SizedBox(height: K.s2),
                    Center(child: suggest),
                  ],
                ),
              ),
            )
          : ListView.builder(
              keyboardDismissBehavior: ScrollViewKeyboardDismissBehavior.onDrag,
              padding: const EdgeInsets.only(bottom: K.s3),
              itemCount: matches.length + 1,
              itemBuilder: (context, i) {
                if (i == matches.length) {
                  return Padding(
                    padding: const EdgeInsets.fromLTRB(K.s2, K.s3, K.s4, 0),
                    child: suggest,
                  );
                }
                final card = matches[i];
                final header = i == 0 || matches[i - 1].bank != card.bank;
                return Column(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    if (header)
                      Padding(
                        padding: const EdgeInsets.fromLTRB(16, 12, 16, 4),
                        child: Text(card.bank, style: K.label),
                      ),
                    ListTile(
                      leading: CardArtwork(card),
                      title: Text(card.name),
                      trailing: const TypeMarker('card'),
                      onTap: () => Navigator.pop(context, card),
                    ),
                  ],
                );
              },
            ),
      bottomDock: PickerBottomDock(
        chips: (fixedBank == null || fixedBank.isEmpty) && banks.length > 2
            ? PickerCategoryChips(
                key: const ValueKey('card-bank-chips'),
                sections: banks,
                selected: chosenBank,
                onSelected: (value) => setState(() => _bank = value),
              )
            : null,
        searchField: PickerSearchField(
          key: const ValueKey('card-catalogue-search'),
          hintText: 'Search cards',
          onChanged: (v) => setState(() => _query = v),
        ),
      ),
    );
  }
}

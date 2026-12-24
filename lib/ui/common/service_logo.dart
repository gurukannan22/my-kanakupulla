import 'dart:typed_data';

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_svg/flutter_svg.dart';

import '../../application/device_services.dart';
import '../../domain/planner.dart';
import '../../domain/tracked_plan.dart';
import '../../domain/tracked_services.dart';
import '../theme.dart';
import 'app_services.dart';
import 'bank_logo.dart' show isRasterLogo;
import 'header_block.dart';

IconData trackerIcon(PaymentPreset preset) => switch (preset) {
  PaymentPreset.ott => Icons.play_circle_rounded,
  PaymentPreset.app => Icons.auto_awesome_rounded,
  PaymentPreset.membership => Icons.card_membership_rounded,
  PaymentPreset.gym => Icons.fitness_center_rounded,
  PaymentPreset.mobile => Icons.smartphone_rounded,
  PaymentPreset.dth => Icons.tv_rounded,
  PaymentPreset.internet => Icons.wifi_rounded,
  PaymentPreset.medicine => Icons.medication_rounded,
  PaymentPreset.supply => Icons.inventory_2_rounded,
  PaymentPreset.insurance => Icons.verified_user_rounded,
  PaymentPreset.document => Icons.description_rounded,
  _ => Icons.autorenew_rounded,
};

/// The colour of a plan without a brand of its own.
Color trackerColor(PaymentPreset preset) => switch (preset) {
  PaymentPreset.medicine => const Color(0xff1e8f59),
  PaymentPreset.supply => const Color(0xffbf6420),
  PaymentPreset.insurance => const Color(0xffa86d00),
  PaymentPreset.document => const Color(0xff86701f),
  PaymentPreset.mobile => const Color(0xff2c6fb5),
  PaymentPreset.dth || PaymentPreset.internet => const Color(0xff3d6bc4),
  PaymentPreset.gym || PaymentPreset.membership => const Color(0xffc2447c),
  PaymentPreset.app => const Color(0xff6b52b8),
  _ => const Color(0xff266f8c),
};

/// The colour of one plan's page: its brand, else its type.
Color planTint(PlannerItem item) => switch (item.brand) {
  // A little deeper than the brand, so its logo stands out on the header.
  final brand? when brand.isBrand && brand.color != null => Color.lerp(
    Color(brand.color!),
    Colors.black,
    .2,
  )!,
  _ => trackerColor(item.payment.preset),
};

/// The look of a tracked plan: its own logo link, else its brand's logo, else
/// the icon of its type. A brand shows its initials until the logo is on the
/// phone, so the screen works offline too.
class ServiceLogo extends ConsumerStatefulWidget {
  const ServiceLogo({
    super.key,
    required this.preset,
    this.service,
    this.logoUrl,
    this.size = 40,
  });

  ServiceLogo.forPlan(PlannerItem item, {super.key, this.size = 40})
    : preset = item.payment.preset,
      service = item.brand,
      logoUrl = item.payment.logoUrl;

  final PaymentPreset preset;
  final TrackedService? service;
  final String? logoUrl;
  final double size;

  /// What the logo cache is asked for.
  String? get slug => logoUrl != null
      ? 'link:$logoUrl'
      : service != null && service!.isBrand
      ? 'service:${service!.key}'
      : null;

  @override
  ConsumerState<ServiceLogo> createState() => _ServiceLogoState();
}

class _ServiceLogoState extends ConsumerState<ServiceLogo> {
  Uint8List? _bytes;
  BankLogoSource? _source;
  int _request = 0;

  @override
  void didUpdateWidget(ServiceLogo old) {
    super.didUpdateWidget(old);
    if (old.slug != widget.slug) _load();
  }

  void _load() {
    final request = ++_request;
    final slug = widget.slug, source = _source;
    _bytes = slug == null ? null : source?.peek(slug);
    if (slug == null || source == null || _bytes != null) return;
    source.load(slug).then((bytes) {
      if (mounted && bytes != null && request == _request) {
        setState(() => _bytes = bytes);
      }
    });
  }

  @override
  Widget build(BuildContext context) {
    final source = ref.watch(bankLogoSourceProvider);
    if (!identical(source, _source)) {
      _source = source;
      _load();
    }
    // The name is always written beside the logo.
    return ExcludeSemantics(child: _picture(context));
  }

  Widget _picture(BuildContext context) {
    final bytes = _bytes, size = widget.size;
    if (bytes == null) return _fallback();
    if (isRasterLogo(bytes)) {
      return _tile(
        Image.memory(
          bytes,
          width: size,
          height: size,
          fit: BoxFit.cover,
          cacheWidth: (size * MediaQuery.devicePixelRatioOf(context)).ceil(),
          gaplessPlayback: true,
          errorBuilder: (_, _, _) => _fallback(),
        ),
      );
    }
    return SvgPicture.memory(
      bytes,
      width: size,
      height: size,
      placeholderBuilder: (_) => _fallback(),
      errorBuilder: (_, _, _) => _fallback(),
      imageBuilder: (_, child) => _tile(child),
    );
  }

  BorderRadius get _radius => BorderRadius.circular(widget.size * .26);

  Widget _tile(Widget child) => Container(
    width: widget.size,
    height: widget.size,
    clipBehavior: Clip.antiAlias,
    decoration: BoxDecoration(color: Colors.white, borderRadius: _radius),
    foregroundDecoration: BoxDecoration(
      borderRadius: _radius,
      border: Border.all(color: K.border, width: .5),
    ),
    child: child,
  );

  Widget _fallback() {
    final service = widget.service, size = widget.size;
    if (widget.logoUrl != null || service == null || !service.isBrand) {
      return Container(
        width: size,
        height: size,
        decoration: BoxDecoration(
          color: OnHeader.of(context)
              ? K.onTintFill
              : trackerColor(widget.preset),
          borderRadius: _radius,
        ),
        child: Icon(
          trackerIcon(widget.preset),
          size: size * .54,
          color: K.onTint,
        ),
      );
    }
    return Container(
      width: size,
      height: size,
      alignment: Alignment.center,
      decoration: BoxDecoration(
        color: Color(service.color ?? 0xff5f6368),
        borderRadius: _radius,
      ),
      child: Text(
        _initials(service.name),
        textScaler: TextScaler.noScaling,
        style: TextStyle(
          color: Colors.white,
          fontWeight: FontWeight.w700,
          fontSize: size * .4,
          height: 1,
        ),
      ),
    );
  }

  static String _initials(String name) => name
      .split(' ')
      .where((w) => w != 'recharge')
      .take(2)
      .map((w) => w[0].toUpperCase())
      .join();
}

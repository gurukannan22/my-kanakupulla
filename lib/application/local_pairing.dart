import 'dart:math';

import '../domain/couple_link.dart';

/// In-memory stand-in for the pairing backend. It cannot reach a second
/// device, so a valid code from anyone else is accepted, and the inviter side
/// offers [simulatePartnerJoined] for demonstration.
class LocalPairingService implements PairingService {
  LocalPairingService({Random? random, DateTime Function()? clock})
    : _random = random ?? Random.secure(),
      _clock = clock ?? DateTime.now;
  final Random _random;
  final DateTime Function() _clock;
  CoupleLink _link = const CoupleLink.solo();

  @override
  CoupleLink get link {
    final expires = _link.expiresAt;
    if (_link.status == CoupleStatus.inviting &&
        expires != null &&
        !_clock().isBefore(expires)) {
      _link = const CoupleLink.solo();
    }
    return _link;
  }

  @override
  CoupleLink generateCode() {
    if (link.isLinked) return link;
    final code = List.generate(
      pairingCodeLength,
      (_) => pairingAlphabet[_random.nextInt(pairingAlphabet.length)],
    ).join();
    return _link = CoupleLink.inviting(code, _clock().add(pairingCodeLifetime));
  }

  @override
  void cancelInvite() {
    if (link.status == CoupleStatus.inviting) _link = const CoupleLink.solo();
  }

  @override
  JoinResult joinWithCode(String input) {
    if (link.isLinked) return const JoinRejected('You are already linked.');
    final code = normalizePairingCode(input);
    if (code == null) {
      return const JoinRejected(
        'Codes are 6 letters or numbers, like ABC-234.',
      );
    }
    if (code == _link.code) {
      return const JoinRejected(
        'That is your own code. Your partner needs to enter it.',
      );
    }
    _link = CoupleLink.linked('Partner', _clock());
    return const Joined('Partner');
  }

  void simulatePartnerJoined([String partnerName = 'Partner']) {
    if (link.status == CoupleStatus.inviting) {
      _link = CoupleLink.linked(partnerName, _clock());
    }
  }

  @override
  void leave() => _link = const CoupleLink.solo();
}

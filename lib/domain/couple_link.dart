import 'dart:math';

/// Couple mode is opt-in. Everyone starts solo; a shared space exists only
/// after one person generates a code and the other enters it. Either person
/// can leave at any time, which closes the shared space for both.
enum CoupleStatus { solo, inviting, linked }

class CoupleLink {
  const CoupleLink.solo()
    : status = CoupleStatus.solo,
      code = null,
      expiresAt = null,
      partnerName = null,
      linkedAt = null;
  const CoupleLink.inviting(String this.code, DateTime this.expiresAt)
    : status = CoupleStatus.inviting,
      partnerName = null,
      linkedAt = null;
  const CoupleLink.linked(String this.partnerName, DateTime this.linkedAt)
    : status = CoupleStatus.linked,
      code = null,
      expiresAt = null;

  final CoupleStatus status;
  final String? code, partnerName;
  final DateTime? expiresAt, linkedAt;
  bool get isLinked => status == CoupleStatus.linked;
}

/// Unambiguous characters only (no 0/O, 1/I/L) so codes can be read aloud.
const pairingAlphabet = 'ABCDEFGHJKMNPQRSTUVWXYZ23456789';
const pairingCodeLength = 6;
const pairingCodeLifetime = Duration(minutes: 10);

/// Uppercases, strips spaces and dashes. Returns null when not a valid code.
String? normalizePairingCode(String input) {
  final code = input.toUpperCase().replaceAll(RegExp(r'[\s-]'), '');
  if (code.length != pairingCodeLength) return null;
  return code.split('').every(pairingAlphabet.contains) ? code : null;
}

String formatPairingCode(String code) =>
    code.length <= 3 ? code : '${code.substring(0, 3)}-${code.substring(3)}';

sealed class JoinResult {
  const JoinResult();
}

class Joined extends JoinResult {
  const Joined(this.partnerName);
  final String partnerName;
}

class JoinRejected extends JoinResult {
  const JoinRejected(this.reason);
  final String reason;
}

/// Pairing must be verified by a trusted backend before real data is shared;
/// this interface keeps the UI independent of that implementation.
abstract interface class PairingService {
  CoupleLink get link;
  CoupleLink generateCode();
  void cancelInvite();
  JoinResult joinWithCode(String input);
  void leave();
}

/// In-memory stand-in for the pairing backend. It cannot reach a second
/// device, so a valid code from anyone else is accepted, and the inviter side
/// offers [simulatePartnerJoined] for demonstration.
class DemoPairingService implements PairingService {
  DemoPairingService({Random? random, DateTime Function()? clock})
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

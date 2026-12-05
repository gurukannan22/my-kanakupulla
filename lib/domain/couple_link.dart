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

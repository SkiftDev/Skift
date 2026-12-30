/// Legacy manual-entry validation. Android app sign-in requires no credentials.
class DiscordWebAuthService {
  DiscordWebAuthService._();

  static String? sanitizeCapturedToken(String? raw) {
    if (raw == null) return null;
    var cleaned = raw.trim();
    for (var i = 0; i < 3; i++) {
      final unescaped = cleaned.replaceAll(r'\"', '"');
      if ((unescaped.startsWith('"') && unescaped.endsWith('"')) ||
          (unescaped.startsWith("'") && unescaped.endsWith("'"))) {
        cleaned = unescaped.substring(1, unescaped.length - 1).trim();
      } else {
        break;
      }
    }
    if (cleaned.length < 20) return null;
    final lower = cleaned.toLowerCase();
    if (lower == 'null' || lower == 'undefined') return null;
    if (RegExp(r'\s').hasMatch(cleaned)) return null;
    if (lower.startsWith('bearer ') ||
        lower.startsWith('bot ') ||
        lower.startsWith('basic ')) {
      return null;
    }
    final isMfa = cleaned.startsWith('mfa.') && cleaned.length >= 24;
    final parts = cleaned.split('.');
    final isThreePart = parts.length == 3 &&
        parts[0].length >= 16 &&
        parts[1].length >= 4 &&
        parts[2].length >= 16;
    return (isMfa || isThreePart) ? cleaned : null;
  }
}

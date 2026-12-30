import 'dart:convert';
import 'dart:math';
import 'dart:typed_data';

import 'package:crypto/crypto.dart';

/// PKCE verifier + S256 challenge pair (RFC 7636).
class PkcePair {
  const PkcePair({
    required this.verifier,
    required this.challenge,
  });

  final String verifier;
  final String challenge;
}

/// Password strength breakdown used for live Sign-Up feedback.
class PasswordStrength {
  const PasswordStrength({
    required this.score,
    required this.label,
    required this.hasMinLength,
    required this.hasMixedCase,
    required this.hasDigit,
    required this.hasSymbol,
  });

  /// 0 (empty) to 4 (strong).
  final int score;
  final String label;
  final bool hasMinLength;
  final bool hasMixedCase;
  final bool hasDigit;
  final bool hasSymbol;
}

/// Pure cryptographic and input validation utilities for Skift Auth.
class AuthCrypto {
  const AuthCrypto._();

  static final Random _secureRandom = Random.secure();

  static final RegExp _emailPattern = RegExp(
    r'^[A-Za-z0-9.!#$%&*+/=?^_`{|}~-]+@[A-Za-z0-9-]+(?:\.[A-Za-z0-9-]+)+$',
  );

  /// Generates cryptographically secure random bytes encoded as unpadded base64url.
  static String randomBase64Url([int byteLength = 32]) {
    final bytes = Uint8List(byteLength);
    for (var i = 0; i < byteLength; i++) {
      bytes[i] = _secureRandom.nextInt(256);
    }
    return base64UrlEncode(bytes).replaceAll('=', '');
  }

  /// Generates cryptographically secure random hex string.
  static String randomHex([int byteLength = 16]) {
    final buffer = StringBuffer();
    for (var i = 0; i < byteLength; i++) {
      buffer.write(_secureRandom.nextInt(256).toRadixString(16).padLeft(2, '0'));
    }
    return buffer.toString();
  }

  /// Builds an RFC 7636 S256 PKCE verifier & challenge pair.
  static PkcePair generatePkcePair() {
    final verifier = randomBase64Url(48);
    final challengeBytes = sha256.convert(ascii.encode(verifier)).bytes;
    final challenge = base64UrlEncode(challengeBytes).replaceAll('=', '');
    return PkcePair(verifier: verifier, challenge: challenge);
  }

  /// Derives a salted PBKDF2-HMAC-SHA256 hex digest (32 bytes / 64 hex chars).
  ///
  /// Uses RFC 2898 PBKDF2 with HMAC-SHA256 for on-device password storage.
  static String derivePasswordHash(
    String password,
    String saltHex, {
    int iterations = 12000,
  }) {
    final passwordBytes = utf8.encode(password);
    final saltBytes = _hexToBytes(saltHex);
    final hmac = Hmac(sha256, passwordBytes);

    // PBKDF2 single block (INT_32_BE(1)) yields 32-byte DK for HMAC-SHA256.
    final blockInput = Uint8List(saltBytes.length + 4)
      ..setRange(0, saltBytes.length, saltBytes);
    blockInput[saltBytes.length] = 0;
    blockInput[saltBytes.length + 1] = 0;
    blockInput[saltBytes.length + 2] = 0;
    blockInput[saltBytes.length + 3] = 1;

    var u = Uint8List.fromList(hmac.convert(blockInput).bytes);
    final result = Uint8List.fromList(u);

    for (var i = 1; i < iterations; i++) {
      u = Uint8List.fromList(hmac.convert(u).bytes);
      for (var j = 0; j < result.length; j++) {
        result[j] ^= u[j];
      }
    }

    final hex = StringBuffer();
    for (final b in result) {
      hex.write(b.toRadixString(16).padLeft(2, '0'));
    }
    return hex.toString();
  }

  /// Constant-time string comparison to avoid timing side channels.
  static bool constantTimeEquals(String a, String b) {
    final aBytes = utf8.encode(a);
    final bBytes = utf8.encode(b);
    if (aBytes.length != bBytes.length) return false;
    var diff = 0;
    for (var i = 0; i < aBytes.length; i++) {
      diff |= aBytes[i] ^ bBytes[i];
    }
    return diff == 0;
  }

  /// Popular personal email providers whitelisted for account creation & email
  /// changes (blocks temporary/disposable email domains). Mirrors
  /// `public.is_allowed_signup_email_domain` in `supabase/schema.sql`.
  static const Set<String> allowedSignUpEmailDomains = <String>{
    'gmail.com',
    'googlemail.com',
    'outlook.com',
    'hotmail.com',
    'live.com',
    'msn.com',
    'yahoo.com',
    'ymail.com',
    'icloud.com',
    'me.com',
    'proton.me',
    'protonmail.com',
  };

  /// Normalizes and validates an email address syntax. Returns an error message or null.
  static String? validateEmail(String raw) {
    final normalized = raw.trim().toLowerCase();
    if (normalized.isEmpty) {
      return 'Enter your email address.';
    }
    if (normalized.length > 190 || !_emailPattern.hasMatch(normalized)) {
      return 'Enter a valid email address.';
    }
    return null;
  }

  /// Computes a canonical anti-abuse key for an email address:
  /// - Lowercases and trims
  /// - Strips any `+tag` suffix and removes all dots `.` in the local part
  ///   so dot variations (e.g. `j.doe@gmail.com` and `jdoe@gmail.com`) are
  ///   treated as 1 account
  /// - Maps `googlemail.com` -> `gmail.com`
  static String? canonicalizeEmail(String raw) {
    final normalized = raw.trim().toLowerCase();
    final atIdx = normalized.indexOf('@');
    if (atIdx <= 0 || atIdx >= normalized.length - 1) return null;
    var local = normalized.substring(0, atIdx);
    var domain = normalized.substring(atIdx + 1);
    final plusIdx = local.indexOf('+');
    if (plusIdx >= 0) {
      local = local.substring(0, plusIdx);
    }
    local = local.replaceAll('.', '');
    if (local.isEmpty || domain.isEmpty) return null;
    if (domain == 'googlemail.com') {
      domain = 'gmail.com';
    }
    return '$local@$domain';
  }

  /// Strict anti-abuse validation for account creation and email updates:
  /// - Rejects `+` subaddressing (`user+1@gmail.com`, `user+test@outlook.com`)
  /// - Rejects leading, trailing, or consecutive dots in the local part
  /// - Enforces [allowedSignUpEmailDomains] to block temporary/disposable emails
  static String? validateSignUpEmail(String raw) {
    final basicErr = validateEmail(raw);
    if (basicErr != null) return basicErr;

    final normalized = raw.trim().toLowerCase();
    final atIdx = normalized.indexOf('@');
    final local = normalized.substring(0, atIdx);
    final domain = normalized.substring(atIdx + 1);

    if (local.contains('+')) {
      return 'Email aliases containing "+" are not supported. Please use your primary email address.';
    }
    if (local.startsWith('.') || local.endsWith('.') || local.contains('..')) {
      return 'Please enter a valid email address without leading, trailing, or consecutive dots.';
    }
    if (!allowedSignUpEmailDomains.contains(domain)) {
      return 'This email address is not supported. Please use a different email address.';
    }
    return null;
  }

  /// Validates a display/full name for sign-up.
  static String? validateFullName(String raw) {
    final cleaned = raw.trim().replaceAll(RegExp(r'\s+'), ' ');
    if (cleaned.isEmpty) {
      return 'Enter your name.';
    }
    if (cleaned.length < 2) {
      return 'Name must be at least 2 characters.';
    }
    if (cleaned.length > 80) {
      return 'Name must be 80 characters or fewer.';
    }
    return null;
  }

  /// Validates a password for sign-up / password reset.
  static String? validatePassword(String password) {
    if (password.isEmpty) {
      return 'Enter a password.';
    }
    if (password.length < 8) {
      return 'Password must be at least 8 characters.';
    }
    if (password.length > 256) {
      return 'Password is too long.';
    }
    return null;
  }

  /// Evaluates visual password strength (0..4) for Sign Up indicator.
  static PasswordStrength evaluatePasswordStrength(String password) {
    if (password.isEmpty) {
      return const PasswordStrength(
        score: 0,
        label: '',
        hasMinLength: false,
        hasMixedCase: false,
        hasDigit: false,
        hasSymbol: false,
      );
    }
    final hasMinLength = password.length >= 8;
    final hasMixedCase =
        RegExp(r'[a-z]').hasMatch(password) && RegExp(r'[A-Z]').hasMatch(password);
    final hasDigit = RegExp(r'[0-9]').hasMatch(password);
    final hasSymbol = RegExp(r'[^A-Za-z0-9]').hasMatch(password);

    var score = 0;
    if (hasMinLength) score++;
    if (hasMixedCase) score++;
    if (hasDigit) score++;
    if (hasSymbol || password.length >= 12) score++;
    if (score == 0) score = 1;

    final label = switch (score) {
      1 => 'Weak',
      2 => 'Fair',
      3 => 'Good',
      _ => 'Strong',
    };

    return PasswordStrength(
      score: score,
      label: label,
      hasMinLength: hasMinLength,
      hasMixedCase: hasMixedCase,
      hasDigit: hasDigit,
      hasSymbol: hasSymbol,
    );
  }

  static Uint8List _hexToBytes(String hex) {
    final clean = hex.trim();
    if (clean.isEmpty || clean.length.isOdd) {
      return Uint8List.fromList(utf8.encode(clean));
    }
    final out = Uint8List(clean.length ~/ 2);
    for (var i = 0; i < out.length; i++) {
      final parsed = int.tryParse(clean.substring(i * 2, i * 2 + 2), radix: 16);
      if (parsed == null) {
        return Uint8List.fromList(utf8.encode(clean));
      }
      out[i] = parsed;
    }
    return out;
  }
}

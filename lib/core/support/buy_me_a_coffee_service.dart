import 'package:flutter/foundation.dart';
import 'package:flutter/services.dart';

import '../config/app_config.dart';

enum BuyMeACoffeeOutcome {
  openedBrowser,
  copiedToClipboard,
  sharedNative,
  invalidUrl,
  failed,
}

class BuyMeACoffeeActionResult {
  const BuyMeACoffeeActionResult({
    required this.outcome,
    required this.url,
    required this.message,
  });

  final BuyMeACoffeeOutcome outcome;
  final String url;
  final String message;

  bool get isSuccess =>
      outcome == BuyMeACoffeeOutcome.openedBrowser ||
      outcome == BuyMeACoffeeOutcome.copiedToClipboard ||
      outcome == BuyMeACoffeeOutcome.sharedNative;
}

class CoffeeSupportPreset {
  const CoffeeSupportPreset({
    required this.cups,
    required this.label,
    required this.tagline,
  });

  final int cups;
  final String label;
  final String tagline;
}

typedef ExternalUrlLauncher = Future<bool> Function(String url);
typedef SupportShareInvoker = Future<bool> Function({
  required String text,
  required String subject,
  required String title,
});
typedef SupportClipboardWriter = Future<void> Function(String text);

/// Handles launching, copying, and sharing the Skift Buy Me a Coffee support
/// link via the existing native `com.skift.app/share` platform channel with
/// clean clipboard fallback on desktop, web, and headless widget tests.
class BuyMeACoffeeService {
  const BuyMeACoffeeService({
    this.baseUrl = SkiftAppConfig.defaultBuyMeACoffeeUrl,
    ExternalUrlLauncher? urlLauncher,
    SupportShareInvoker? shareInvoker,
    SupportClipboardWriter? clipboardWriter,
  })  : _urlLauncher = urlLauncher,
        _shareInvoker = shareInvoker,
        _clipboardWriter = clipboardWriter;

  static const MethodChannel _channel = MethodChannel('com.skift.app/share');
  static const int minCoffeeCount = 1;
  static const int maxCoffeeCount = 20;
  static const int pricePerCoffeeUsd = 5;

  static const List<CoffeeSupportPreset> presets = <CoffeeSupportPreset>[
    CoffeeSupportPreset(
      cups: 1,
      label: '1 Coffee',
      tagline: 'Espresso boost',
    ),
    CoffeeSupportPreset(
      cups: 3,
      label: '3 Coffees',
      tagline: 'Studio session',
    ),
    CoffeeSupportPreset(
      cups: 5,
      label: '5 Coffees',
      tagline: 'Super supporter',
    ),
  ];

  final String baseUrl;
  final ExternalUrlLauncher? _urlLauncher;
  final SupportShareInvoker? _shareInvoker;
  final SupportClipboardWriter? _clipboardWriter;

  static int clampCoffeeCount(int count) {
    if (count < minCoffeeCount) return minCoffeeCount;
    if (count > maxCoffeeCount) return maxCoffeeCount;
    return count;
  }

  static int estimatedUsdTotal(int cups) {
    return clampCoffeeCount(cups) * pricePerCoffeeUsd;
  }

  /// Validates that [rawUrl] is an HTTP(S) URI with a non-empty host.
  static Uri? parseValidUrl(String rawUrl) {
    final trimmed = rawUrl.trim();
    if (trimmed.isEmpty) return null;
    final uri = Uri.tryParse(trimmed);
    if (uri == null) return null;
    if (uri.scheme != 'https' && uri.scheme != 'http') return null;
    if (uri.host.isEmpty) return null;
    return uri;
  }

  String get validatedUrl =>
      parseValidUrl(baseUrl)?.toString() ??
      SkiftAppConfig.defaultBuyMeACoffeeUrl;

  Future<BuyMeACoffeeActionResult> openSupportPage({int cups = 1}) async {
    final valid = parseValidUrl(baseUrl);
    if (valid == null) {
      return const BuyMeACoffeeActionResult(
        outcome: BuyMeACoffeeOutcome.invalidUrl,
        url: '',
        message: 'Buy me a coffee link is not configured cleanly.',
      );
    }

    final targetUrl = valid.toString();
    final safeCups = clampCoffeeCount(cups);
    final launcher = _urlLauncher ?? _defaultLaunchUrl;

    if (!kIsWeb) {
      try {
        final opened = await launcher(targetUrl);
        if (opened) {
          final cupWord = safeCups == 1 ? 'coffee' : 'coffees';
          return BuyMeACoffeeActionResult(
            outcome: BuyMeACoffeeOutcome.openedBrowser,
            url: targetUrl,
            message:
                'Opening Buy me a coffee ($safeCups $cupWord) in your browser.',
          );
        }
      } on MissingPluginException {
        // Fallback to clipboard on desktop / headless tests.
      } on PlatformException {
        // Fallback to clipboard when no browser activity can handle the URL.
      } catch (_) {
        // Fallback to clipboard.
      }
    }

    return copySupportLink(
      customSuccessMessage:
          'Link copied to clipboard — paste it in your browser to support Skift.',
    );
  }

  Future<BuyMeACoffeeActionResult> copySupportLink({
    String? customSuccessMessage,
  }) async {
    final valid = parseValidUrl(baseUrl);
    if (valid == null) {
      return const BuyMeACoffeeActionResult(
        outcome: BuyMeACoffeeOutcome.invalidUrl,
        url: '',
        message: 'Buy me a coffee link is not configured cleanly.',
      );
    }

    final targetUrl = valid.toString();
    try {
      final writer = _clipboardWriter ?? _defaultClipboardWrite;
      await writer(targetUrl);
      return BuyMeACoffeeActionResult(
        outcome: BuyMeACoffeeOutcome.copiedToClipboard,
        url: targetUrl,
        message: customSuccessMessage ?? 'Support link copied to clipboard.',
      );
    } catch (_) {
      return BuyMeACoffeeActionResult(
        outcome: BuyMeACoffeeOutcome.failed,
        url: targetUrl,
        message: 'Could not copy support link right now.',
      );
    }
  }

  Future<BuyMeACoffeeActionResult> shareSupportLink() async {
    final valid = parseValidUrl(baseUrl);
    if (valid == null) {
      return const BuyMeACoffeeActionResult(
        outcome: BuyMeACoffeeOutcome.invalidUrl,
        url: '',
        message: 'Buy me a coffee link is not configured cleanly.',
      );
    }

    final targetUrl = valid.toString();
    final shareText = 'Support Skift on Buy Me a Coffee:\n$targetUrl';
    final invoker = _shareInvoker ?? _defaultNativeShare;

    if (!kIsWeb) {
      try {
        final ok = await invoker(
          text: shareText,
          subject: 'Support Skift on Buy Me a Coffee',
          title: 'Share Buy me a coffee',
        );
        if (ok) {
          return BuyMeACoffeeActionResult(
            outcome: BuyMeACoffeeOutcome.sharedNative,
            url: targetUrl,
            message: 'Opened share sheet for Skift support link.',
          );
        }
      } on MissingPluginException {
        // Fallback to clipboard below.
      } on PlatformException {
        // Fallback to clipboard below.
      } catch (_) {
        // Fallback to clipboard below.
      }
    }

    return copySupportLink(
      customSuccessMessage: 'Support link copied to clipboard.',
    );
  }

  /// Copies arbitrary support text (such as a GCash/Maya/Bank account number
  /// or full transfer summary) using the injected or platform clipboard writer.
  Future<BuyMeACoffeeActionResult> copyText(
    String text, {
    required String successMessage,
  }) async {
    final trimmed = text.trim();
    if (trimmed.isEmpty) {
      return const BuyMeACoffeeActionResult(
        outcome: BuyMeACoffeeOutcome.failed,
        url: '',
        message: 'Nothing to copy right now.',
      );
    }
    try {
      final writer = _clipboardWriter ?? _defaultClipboardWrite;
      await writer(trimmed);
      return BuyMeACoffeeActionResult(
        outcome: BuyMeACoffeeOutcome.copiedToClipboard,
        url: trimmed,
        message: successMessage,
      );
    } catch (_) {
      return const BuyMeACoffeeActionResult(
        outcome: BuyMeACoffeeOutcome.failed,
        url: '',
        message: 'Could not copy details right now.',
      );
    }
  }

  static Future<bool> _defaultLaunchUrl(String url) async {
    final result = await _channel.invokeMethod<bool>(
      'openUrl',
      <String, dynamic>{'url': url},
    );
    return result == true;
  }

  static Future<bool> _defaultNativeShare({
    required String text,
    required String subject,
    required String title,
  }) async {
    final result = await _channel.invokeMethod<bool>(
      'shareText',
      <String, dynamic>{
        'text': text,
        'subject': subject,
        'title': title,
      },
    );
    return result == true;
  }

  static Future<void> _defaultClipboardWrite(String text) {
    return Clipboard.setData(ClipboardData(text: text));
  }
}

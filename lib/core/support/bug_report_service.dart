import 'dart:io' show Platform;

import 'package:dio/dio.dart';
import 'package:flutter/foundation.dart' show kIsWeb;
import 'package:material_ui/material_ui.dart' show ThemeMode;

import '../audio/audio_output_service.dart';
import '../audio/skift_audio_controller.dart';
import '../auth/auth_models.dart';
import '../config/app_config.dart';
import '../models/audio_fx_state.dart';
import '../providers/skift_providers.dart';

/// Matches the CHECK constraint on `public.bug_reports.category`.
enum BugReportCategory {
  bug('bug', 'Bug'),
  audio('audio', 'Audio / DSP'),
  playback('playback', 'Playback'),
  ui('ui', 'UI'),
  crash('crash', 'Crash'),
  other('other', 'Other');

  const BugReportCategory(this.id, this.label);

  final String id;
  final String label;
}

class BugReportPayload {
  const BugReportPayload({
    required this.category,
    required this.title,
    required this.description,
    required this.appVersion,
    required this.platform,
    required this.uiStyle,
    required this.includeDiagnostics,
    this.reporterEmail,
    this.userId,
    this.diagnostics = const <String, dynamic>{},
  });

  final BugReportCategory category;
  final String title;
  final String description;
  final String appVersion;
  final String platform;
  final String uiStyle;
  final bool includeDiagnostics;
  final String? reporterEmail;
  final String? userId;
  final Map<String, dynamic> diagnostics;

  Map<String, dynamic> toRow() {
    final email = reporterEmail?.trim() ?? '';
    return <String, dynamic>{
      if (userId != null && userId!.trim().isNotEmpty) 'user_id': userId!.trim(),
      if (email.isNotEmpty) 'reporter_email': email,
      'category': category.id,
      'title': title.trim(),
      'description': description.trim(),
      'app_version': appVersion.trim(),
      'platform': platform.trim(),
      'ui_style': uiStyle.trim(),
      'diagnostics': includeDiagnostics ? diagnostics : <String, dynamic>{},
    };
  }
}

class BugReportResult {
  const BugReportResult._({
    required this.ok,
    this.errorMessage,
    this.statusCode,
  });

  const BugReportResult.success({int? statusCode})
      : this._(ok: true, statusCode: statusCode);

  const BugReportResult.failure(String message, {int? statusCode})
      : this._(ok: false, errorMessage: message, statusCode: statusCode);

  final bool ok;
  final String? errorMessage;
  final int? statusCode;
}

/// Submits user bug & diagnostics reports directly to Supabase PostgREST
/// (`/rest/v1/bug_reports`), supporting both signed-in and guest sessions.
class BugReportService {
  BugReportService({
    required SkiftAppConfig config,
    Dio? dio,
  })  : _config = config,
        _dio = dio ??
            Dio(
              BaseOptions(
                connectTimeout: const Duration(seconds: 12),
                sendTimeout: const Duration(seconds: 12),
                receiveTimeout: const Duration(seconds: 15),
                validateStatus: (_) => true,
              ),
            );

  static const int minTitleLength = 3;
  static const int maxTitleLength = 120;
  static const int minDescriptionLength = 5;
  static const int maxDescriptionLength = 4000;

  final SkiftAppConfig _config;
  final Dio _dio;

  static String currentPlatformLabel() {
    if (kIsWeb) return 'web';
    return Platform.operatingSystem;
  }

  static String currentPlatformDetail() {
    if (kIsWeb) return 'web';
    return '${Platform.operatingSystem} ${Platform.operatingSystemVersion}';
  }

  static String currentAppVersion() =>
      '1.0.0+${SkiftAppConfig.appBuildNumber}';

  /// Collects privacy-safe technical telemetry only (no track titles, URLs,
  /// local file paths, tokens, cookies, or credentials).
  static Map<String, dynamic> collectDiagnostics({
    required AppSettingsState settings,
    required ThemeMode themeMode,
    required AudioFxState fx,
    required AudioOutputState output,
    required PlaybackState playback,
  }) {
    final activeDevice = output.activeDevice;
    return <String, dynamic>{
      'appVersion': currentAppVersion(),
      'platform': currentPlatformDetail(),
      'uiStyle': settings.uiStyle.id,
      'minxM3eVariant': settings.minxM3eVariant.id,
      'classicCleanMode': settings.classicCleanMode,
      'themeMode': themeMode.name,
      'offlineMode': settings.offlineMode,
      'reduceMotion': settings.reduceMotion,
      'hapticsEnabled': settings.hapticsEnabled,
      'audioOutput': <String, dynamic>{
        'name': activeDevice.name,
        'kind': activeDevice.kind.name,
        'isExternal': activeDevice.isExternal,
        'volumePercent': (output.volume * 100).round(),
        'preciseVolumeEnabled': output.preciseVolumeEnabled,
      },
      'audioFx': <String, dynamic>{
        'quality': fx.quality.name,
        'masterBypass': fx.masterBypass,
        'eqEnabled': fx.eqEnabled,
        'soundLabFxEnabled': fx.soundLabFxEnabled,
        'toneEnabled': fx.toneEnabled,
        'autoEqEnabled': fx.autoEqEnabled,
        'eqMode': fx.eqMode.name,
        'graphicBandCount': fx.graphicBandCount,
        'autoPreamp': fx.autoPreamp,
        'limiterEnabled': fx.limiterEnabled,
        'activeModuleCount': fx.activeModuleCount,
      },
      'playback': <String, dynamic>{
        'isPlaying': playback.isPlaying,
        'isBuffering': playback.isBuffering,
        'hasTrack': playback.currentTrack != null,
        'trackProvider': playback.currentTrack?.provider.name,
        'isLive': playback.currentTrack?.isLive ?? false,
      },
    };
  }

  static String? validateTitle(String raw) {
    final len = raw.trim().length;
    if (len < minTitleLength) {
      return 'Title must be at least $minTitleLength characters.';
    }
    if (len > maxTitleLength) {
      return 'Title must be under $maxTitleLength characters.';
    }
    return null;
  }

  static String? validateDescription(String raw) {
    final len = raw.trim().length;
    if (len < minDescriptionLength) {
      return 'Please add at least $minDescriptionLength characters describing the issue.';
    }
    if (len > maxDescriptionLength) {
      return 'Description must be under $maxDescriptionLength characters.';
    }
    return null;
  }

  Future<BugReportResult> submit(
    BugReportPayload payload, {
    AuthSession? session,
  }) async {
    if (!_config.isSupabaseConfigured) {
      return const BugReportResult.failure(
        'Supabase is not configured in this build.',
      );
    }
    final titleErr = validateTitle(payload.title);
    if (titleErr != null) {
      return BugReportResult.failure(titleErr);
    }
    final descErr = validateDescription(payload.description);
    if (descErr != null) {
      return BugReportResult.failure(descErr);
    }

    final baseUrl = _config.supabaseUrl.trim().replaceAll(RegExp(r'/+$'), '');
    final apiKey = _config.supabasePublishableKey.trim();
    final bearer =
        (session != null && session.accessToken.trim().isNotEmpty)
            ? session.accessToken.trim()
            : apiKey;

    try {
      final response = await _dio.post<dynamic>(
        '$baseUrl/rest/v1/bug_reports',
        data: payload.toRow(),
        options: Options(
          validateStatus: (_) => true,
          headers: <String, dynamic>{
            'apikey': apiKey,
            'Authorization': 'Bearer $bearer',
            'Content-Type': 'application/json',
            'Prefer': 'return=minimal',
          },
        ),
      );
      final status = response.statusCode ?? 0;
      if (status >= 200 && status < 300) {
        return BugReportResult.success(statusCode: status);
      }
      if (status == 404 || status == 400) {
        final body = response.data?.toString() ?? '';
        if (body.contains('PGRST205') || body.contains('bug_reports')) {
          return BugReportResult.failure(
            'Bug report endpoint is not set up on Supabase yet (run supabase/bug_reports.sql).',
            statusCode: status,
          );
        }
      }
      if (status == 401 || status == 403) {
        return BugReportResult.failure(
          'Supabase rejected the report due to permissions. Check RLS policies on public.bug_reports.',
          statusCode: status,
        );
      }
      return BugReportResult.failure(
        'Could not submit report (HTTP $status). Please try again.',
        statusCode: status,
      );
    } on DioException catch (e) {
      if (e.type == DioExceptionType.connectionTimeout ||
          e.type == DioExceptionType.receiveTimeout ||
          e.type == DioExceptionType.sendTimeout ||
          e.type == DioExceptionType.connectionError) {
        return const BugReportResult.failure(
          'No connection to Supabase. Check your internet and try again.',
        );
      }
      return BugReportResult.failure(
        'Network error submitting report: ${e.message ?? 'unknown error'}.',
      );
    } catch (_) {
      return const BugReportResult.failure(
        'Unexpected error submitting report. Please try again.',
      );
    }
  }
}

import 'dart:async';

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_svg/flutter_svg.dart';
import 'package:material_ui/material_ui.dart';

import '../../../core/audio/spatial_stream_policy.dart';
import '../../../core/providers/audio_provider_extensions_controller.dart';
import '../../../core/providers/skift_providers.dart';
import '../../../core/theme/skift_scroll_behavior.dart';
import '../../../core/theme/skift_theme.dart';
import '../../../shared/widgets/audio_settings_controls.dart';
import '../../../shared/widgets/inline_svg_icons.dart';

/// Compact Settings page for Skift's built-in audio providers and
/// external HTTP JSON addon URLs (`/manifest.json`, `/search`,
/// `/stream/{id}`).
///
/// Every toggle and added URL directly drives live stream probing and playback
/// resolution inside `DirectLosslessProvidersClient` and `SkiftAudioController`.
class AudioProviderExtensionsPage extends ConsumerStatefulWidget {
  const AudioProviderExtensionsPage({super.key});

  @override
  ConsumerState<AudioProviderExtensionsPage> createState() =>
      _AudioProviderExtensionsPageState();
}

class _AudioProviderExtensionsPageState
    extends ConsumerState<AudioProviderExtensionsPage> {
  final TextEditingController _addonUrlController = TextEditingController();
  String? _addError;

  @override
  void dispose() {
    _addonUrlController.dispose();
    super.dispose();
  }

  Future<void> _submitAddonUrl() async {
    final raw = _addonUrlController.text.trim();
    if (raw.isEmpty) {
      setState(() => _addError = 'Paste an addon URL first.');
      return;
    }
    setState(() => _addError = null);
    final err = await ref
        .read(audioProviderExtensionsProvider.notifier)
        .addAddonByUrl(raw);
    if (!mounted) return;
    if (err != null) {
      setState(() => _addError = err);
      return;
    }
    _addonUrlController.clear();
    setState(() => _addError = null);
  }

  void _openOptionsSheet() {
    showModalBottomSheet<void>(
      context: context,
      backgroundColor: context.modalSheetColor,
      showDragHandle: false,
      isScrollControlled: true,
      useSafeArea: true,
      builder: (context) => const _RoutingOptions(),
    );
  }

  @override
  Widget build(BuildContext context) {
    final colors = context.tokens;
    final state = ref.watch(audioProviderExtensionsProvider);
    final ctrl = ref.read(audioProviderExtensionsProvider.notifier);
    final reduce =
        ref.watch(appSettingsProvider.select((s) => s.reduceMotion)) ||
            MediaQuery.disableAnimationsOf(context);
    return DefaultTabController(
      length: 2,
      animationDuration:
          reduce ? Duration.zero : const Duration(milliseconds: 300),
      child: Scaffold(
        key: const Key('settings_page_provider_extensions'),
        backgroundColor: colors.canvas,
        appBar: AppBar(
          leading: const BackButton(),
          titleSpacing: 0,
          centerTitle: true,
          backgroundColor: colors.canvas,
          title: FittedBox(
            fit: BoxFit.scaleDown,
            child: Text(
              'Provider Extensions',
              style: context.text.titleLarge
                  ?.copyWith(fontSize: 19, fontWeight: FontWeight.w700),
            ),
          ),
          actions: [
            IconButton(
              key: const Key('ext_more_menu_button'),
              tooltip: 'Routing options',
              onPressed: _openOptionsSheet,
              icon: const Icon(Icons.tune_rounded),
            ),
          ],
        ),
        body: SafeArea(
          top: false,
          child: Center(
            child: ConstrainedBox(
              constraints: const BoxConstraints(maxWidth: 600),
              child: Column(
                children: [
                  Padding(
                    padding: const EdgeInsets.symmetric(horizontal: 20),
                    child: TabBar(
                      labelColor: colors.ink,
                      unselectedLabelColor: colors.inkMuted,
                      indicatorColor: colors.accent,
                      indicatorSize: TabBarIndicatorSize.tab,
                      dividerColor: colors.border,
                      splashFactory: NoSplash.splashFactory,
                      overlayColor:
                          const WidgetStatePropertyAll(Colors.transparent),
                      enableFeedback: false,
                      tabs: [
                        Tab(
                          key: const Key('ext_tab_builtin'),
                          child: FittedBox(
                            fit: BoxFit.scaleDown,
                            child: Text(
                              'Built-in (${state.enabledBuiltInCount})',
                            ),
                          ),
                        ),
                        Tab(
                          key: const Key('ext_tab_addons'),
                          child: FittedBox(
                            fit: BoxFit.scaleDown,
                            child: Text('Add-ons (${state.addons.length})'),
                          ),
                        ),
                      ],
                    ),
                  ),
                  Expanded(
                    child: TabBarView(
                      children: [
                        _builtIn(state, ctrl),
                        _addons(state, ctrl),
                      ],
                    ),
                  ),
                ],
              ),
            ),
          ),
        ),
      ),
    );
  }

  Widget _builtIn(
    AudioProviderExtensionsState state,
    AudioProviderExtensionsController ctrl,
  ) {
    return ListView(
      key: const PageStorageKey('ext_sources'),
      padding: const EdgeInsets.fromLTRB(14, 4, 14, 32),
      physics: SkiftScrollPhysics.sheet,
      children: [
        AudioSection(
          'Audio sources',
          Icons.headphones_rounded,
          children: [
            for (final provider
                in kSkiftDefaultProviders.where((v) => v.group == 'audio'))
              if (provider.toggleable)
                AudioToggle(
                  provider.name,
                  state.isBuiltInEnabled(provider.id),
                  (v) => ctrl.setBuiltInProviderEnabled(provider.id, v),
                  leading: _BuiltInProviderBadge(providerId: provider.id),
                  switchKey: Key('ext_builtin_toggle_${provider.id}'),
                  detail: switch (provider.id) {
                    'ytmusic' => 'Opus / AAC · Search and fallback',
                    'kuwo' => 'FLAC fallback',
                    'monochrome' => '16 / 24-bit FLAC',
                    _ => provider.formatBadge,
                  },
                )
              else
                _fixedSource(provider),
          ],
        ),
        AudioSection(
          'Discovery & sync',
          Icons.sync_rounded,
          children: [
            for (final provider
                in kSkiftDefaultProviders.where((v) => v.group == 'sync'))
              _fixedSource(provider),
          ],
        ),
      ],
    );
  }

  Widget _fixedSource(BuiltInProviderSpec provider) => AudioRow(
        provider.name,
        leading: _BuiltInProviderBadge(providerId: provider.id),
        detail: provider.role,
      );

  Widget _addons(
    AudioProviderExtensionsState state,
    AudioProviderExtensionsController ctrl,
  ) {
    final colors = context.tokens;
    return ListView(
      key: const PageStorageKey('ext_addons'),
      padding: const EdgeInsets.fromLTRB(14, 4, 14, 32),
      physics: SkiftScrollPhysics.sheet,
      keyboardDismissBehavior: ScrollViewKeyboardDismissBehavior.onDrag,
      children: [
        AudioSection(
          'Add a source',
          Icons.link_rounded,
          children: [
            Padding(
              padding: const EdgeInsets.symmetric(vertical: 10),
              child: TextField(
                key: const Key('ext_addon_url_input'),
                controller: _addonUrlController,
                keyboardType: TextInputType.url,
                textInputAction: TextInputAction.done,
                autocorrect: false,
                enabled: !state.isAddingAddon,
                onSubmitted: (_) => _submitAddonUrl(),
                decoration: InputDecoration(
                  labelText: 'Add-on URL',
                  hintText: 'https://example.com/manifest.json',
                  hintStyle: context.text.bodySmall,
                  errorText: _addError,
                  errorMaxLines: 4,
                  fillColor: colors.ink.withValues(alpha: .06),
                  filled: true,
                  suffixIcon: IconButton(
                    key: const Key('ext_addon_add_button'),
                    tooltip: 'Add source',
                    onPressed: state.isAddingAddon ? null : _submitAddonUrl,
                    icon: state.isAddingAddon
                        ? const SizedBox.square(
                            dimension: 19,
                            child: CircularProgressIndicator(strokeWidth: 2),
                          )
                        : Icon(Icons.add_circle_rounded, color: colors.accent),
                  ),
                ),
              ),
            ),
          ],
        ),
        if (state.addons.isEmpty)
          Padding(
            padding: const EdgeInsets.fromLTRB(12, 6, 12, 0),
            child: Text(
              'Paste the URL of a trusted provider. Skift checks its manifest before adding it to search and playback.',
              style: context.text.bodySmall,
            ),
          )
        else
          AudioSection(
            'Installed add-ons',
            Icons.extension_outlined,
            children: [
              for (final addon in state.addons)
                Column(
                  key: Key('ext_addon_row_${addon.id}'),
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    AudioToggle(
                      addon.displayName,
                      addon.enabled,
                      (_) => ctrl.toggleAddon(addon.baseUrl),
                      detail: 'v${addon.manifest.version} · ${addon.baseUrl}',
                    ),
                    if (addon.manifest.qualityOptions.length > 1)
                      AudioScale(
                        title: 'Quality',
                        choices: {
                          for (final o in addon.manifest.qualityOptions)
                            o.value: o.label,
                        },
                        value: addon.pickedQuality ??
                            addon.manifest.qualityOptions.first.value,
                        optionKey: (v) => Key('ext_quality_${addon.id}_$v'),
                        onChanged: (v) =>
                            ctrl.setAddonQuality(addon.baseUrl, v),
                      ),
                    Wrap(
                      alignment: WrapAlignment.end,
                      children: [
                        TextButton(
                          onPressed: () =>
                              ctrl.refreshAddonManifest(addon.baseUrl),
                          child: const Text('Refresh'),
                        ),
                        TextButton(
                          onPressed: () => ctrl.removeAddon(addon.baseUrl),
                          child: Text(
                            'Remove',
                            style: TextStyle(color: colors.danger),
                          ),
                        ),
                      ],
                    ),
                  ],
                ),
            ],
          ),
      ],
    );
  }
}

class _RoutingOptions extends ConsumerWidget {
  const _RoutingOptions();

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final state = ref.watch(audioProviderExtensionsProvider);
    final ctrl = ref.read(audioProviderExtensionsProvider.notifier);
    final caps = ref.watch(audioServiceCapabilitiesProvider).valueOrNull;
    final support = caps?.toSpatialCodecSupport() ?? state.spatialCodecSupport;
    return SafeArea(
      top: false,
      child: SingleChildScrollView(
        key: const Key('ext_more_options_sheet'),
        padding: const EdgeInsets.fromLTRB(6, 0, 6, 16),
        child: AudioSection(
          'Routing options',
          Icons.alt_route_rounded,
          onSheet: true,
          children: [
            AudioToggle(
              'FLAC / Hi-Res First',
              state.preferLosslessThenYtFallback,
              ctrl.setPreferLosslessThenYtFallback,
              switchKey: const Key('ext_prefer_lossless_toggle'),
              detail: 'Try lossless sources before YouTube Music.',
            ),
            AudioToggle(
              'YouTube Music',
              state.ytMusicFallbackEnabled,
              ctrl.setYtMusicFallbackEnabled,
              key: const Key('ext_builtin_ytmusic_card'),
              switchKey: const Key('ext_builtin_ytmusic_toggle'),
              detail: 'Include YouTube Music when finding streams.',
            ),
            AudioScale(
              key: const Key('ext_spatial_stream_card'),
              title: 'Dolby Atmos',
              choices: const {
                SpatialStreamMode.off: 'Stereo',
                SpatialStreamMode.auto: 'Auto',
                SpatialStreamMode.force: 'Force',
              },
              optionKey: (m) => Key('ext_spatial_mode_${m.storageValue}'),
              value: state.spatialStreamMode,
              onChanged: ctrl.setSpatialStreamMode,
              detail:
                  '${state.spatialStreamMode.description} ${support.summaryLabel}',
            ),
          ],
        ),
      ),
    );
  }
}

class _BuiltInProviderBadge extends StatelessWidget {
  const _BuiltInProviderBadge({required this.providerId});

  final String providerId;
  static const double size = 30;

  static const String _tidalSvg = '''
<svg xmlns="http://www.w3.org/2000/svg" viewBox="0 0 48 48" fill="none">
  <rect x="1.5" y="1.5" width="45" height="45" rx="12" fill="#0B0C10" stroke="#FFFFFF" stroke-opacity="0.24" stroke-width="1.5"/>
  <path d="M13 15.6L18.4 21L13 26.4L7.6 21Z" fill="#FFFFFF"/>
  <path d="M24 15.6L29.4 21L24 26.4L18.6 21Z" fill="#FFFFFF"/>
  <path d="M35 15.6L40.4 21L35 26.4L29.6 21Z" fill="#FFFFFF"/>
  <path d="M24 26.6L29.4 32L24 37.4L18.6 32Z" fill="#FFFFFF"/>
</svg>''';

  static const String _monochromeSvg = '''
<svg xmlns="http://www.w3.org/2000/svg" viewBox="0 0 48 48" fill="none">
  <circle cx="24" cy="24" r="22.5" fill="#101217" stroke="#FFFFFF" stroke-opacity="0.28" stroke-width="1.5"/>
  <path d="M24 2A22 22 0 0 1 24 46V2Z" fill="#F5F6F8"/>
  <circle cx="24" cy="24" r="7.5" fill="#101217" stroke="#F5F6F8" stroke-width="2.2"/>
  <circle cx="24" cy="24" r="2.6" fill="#F5F6F8"/>
</svg>''';

  static const String _qobuzSvg = '''
<svg xmlns="http://www.w3.org/2000/svg" viewBox="0 0 48 48" fill="none">
  <circle cx="24" cy="24" r="22.5" fill="#161B26" stroke="#4D8DFF" stroke-opacity="0.55" stroke-width="1.5"/>
  <circle cx="23.5" cy="23.5" r="11.5" stroke="#FFFFFF" stroke-width="3.4"/>
  <circle cx="23.5" cy="23.5" r="3.2" fill="#4D8DFF"/>
  <path d="M29.8 29.8L36.2 36.2" stroke="#FFFFFF" stroke-width="3.6" stroke-linecap="round"/>
</svg>''';

  static const String _kuwoSvg = '''
<svg xmlns="http://www.w3.org/2000/svg" viewBox="0 0 48 48" fill="none">
  <circle cx="24" cy="24" r="23" fill="#FFB800"/>
  <path d="M16 14V34M16 24L27.5 14.5M20.5 21.5L31.5 34" stroke="#FFFFFF" stroke-width="3.8" stroke-linecap="round" stroke-linejoin="round"/>
  <circle cx="33" cy="16" r="2.6" fill="#FFFFFF"/>
</svg>''';

  static const String _jioSaavnSvg = '''
<svg xmlns="http://www.w3.org/2000/svg" viewBox="0 0 48 48" fill="none">
  <circle cx="24" cy="24" r="23" fill="#2BC5B4"/>
  <path d="M31.5 16.5C29.6 14.5 26.6 13.8 23.6 14.5C19.5 15.4 17.5 18.7 19.2 21.2C20.9 23.6 26.2 23.6 28.4 26.2C30.4 28.6 28.6 32.5 24.4 33.4C21.2 34.1 18.0 33.1 16.2 31.0" stroke="#FFFFFF" stroke-width="3.8" stroke-linecap="round"/>
</svg>''';

  static const String _spotifySvg = '''
<svg viewBox="0 0 24 24" xmlns="http://www.w3.org/2000/svg">
  <rect width="24" height="24" rx="5.5" fill="#1DB954"/>
  <path fill="none" stroke="#0B0A0F" stroke-width="2.15" stroke-linecap="round" d="M6.3 9.4c3.65-1.08 8.2-.88 11.5.96"/>
  <path fill="none" stroke="#0B0A0F" stroke-width="1.85" stroke-linecap="round" d="M7.25 12.85c2.95-.86 6.55-.66 9.4.82"/>
  <path fill="none" stroke="#0B0A0F" stroke-width="1.55" stroke-linecap="round" d="M8.15 16.05c2.35-.66 5.15-.5 7.45.66"/>
</svg>''';

  @override
  Widget build(BuildContext context) {
    final Widget icon = switch (providerId) {
      'tidal' => SvgPicture.string(
          _tidalSvg,
          width: size,
          height: size,
          fit: BoxFit.contain,
        ),
      'monochrome' => SvgPicture.string(
          _monochromeSvg,
          width: size,
          height: size,
          fit: BoxFit.contain,
        ),
      'arcod' => SvgPicture.string(
          _qobuzSvg,
          width: size,
          height: size,
          fit: BoxFit.contain,
        ),
      'kuwo' => SvgPicture.string(
          _kuwoSvg,
          width: size,
          height: size,
          fit: BoxFit.contain,
        ),
      'jiosaavn' => SvgPicture.string(
          _jioSaavnSvg,
          width: size,
          height: size,
          fit: BoxFit.contain,
        ),
      'spotify' => SvgPicture.string(
          _spotifySvg,
          width: size,
          height: size,
          fit: BoxFit.contain,
        ),
      'soundcloud' => buildInlineOrAssetSvg(
          'assets/icons/soundcloud.svg',
          size: size,
        ),
      _ => buildInlineOrAssetSvg(
          'assets/icons/yt_music.svg',
          size: size,
        ),
    };

    return SizedBox(width: size, height: size, child: icon);
  }
}

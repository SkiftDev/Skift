import 'package:flutter/widgets.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:google_fonts/google_fonts.dart';
import 'package:skift_app/app.dart';
import 'package:skift_app/core/audio/audio_output_service.dart';
import 'package:skift_app/core/audio/skift_audio_controller.dart';
import 'package:skift_app/core/config/app_config.dart';
import 'package:skift_app/core/models/audio_fx_state.dart';
import 'package:skift_app/core/models/home_feed.dart';
import 'package:skift_app/core/models/media_track.dart';
import 'package:skift_app/core/models/player_appearance.dart';
import 'package:skift_app/core/network/direct_soundcloud_client.dart';
import 'package:skift_app/core/network/direct_ytmusic_client.dart';
import 'package:skift_app/core/providers/skift_providers.dart';
import 'package:skift_app/features/player/widgets/audio_output_svg_icons.dart';
import 'package:shared_preferences/shared_preferences.dart';

class _TestAudioOutputNotifier extends AudioOutputNotifier {
  _TestAudioOutputNotifier(AudioOutputState initial)
      : super(enablePlatformBridge: false) {
    state = initial;
  }
}

class _TestAudioController extends SkiftAudioController {
  _TestAudioController(PlaybackState initial)
      : super(
          readConfig: () => const SkiftAppConfig(apiBaseUrl: ''),
          readFx: () => AudioFxState(),
          ytMusicClient: DirectYtMusicClient(),
          soundCloudClient: DirectSoundCloudClient(),
        ) {
    state = initial;
  }
}

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  GoogleFonts.config.allowRuntimeFetching = false;

  setUp(() {
    SharedPreferences.setMockInitialValues(<String, Object>{});
  });

  group('Spotify Connect-style audio output device detection & switcher', () {
    test('AudioOutputState parses exact Bluetooth device names from native payload', () {
      final parsed = AudioOutputState.fromPayload(<Object?, Object?>{
        'devices': <Object?>[
          <Object?, Object?>{
            'id': 42,
            'name': 'Sony WH-1000XM5',
            'subtitle': 'Bluetooth · 48 kHz',
            'kind': 'bluetooth',
            'isActive': true,
            'isExternal': true,
            'maxSampleRateHz': 48000,
          },
          <Object?, Object?>{
            'id': 1,
            'name': 'This phone',
            'subtitle': 'Pixel 9 Pro',
            'kind': 'speaker',
            'isActive': false,
            'isExternal': false,
          },
        ],
        'activeDeviceId': 42,
        'volume': 0.65,
        'supported': true,
      });

      expect(parsed.isSupported, isTrue);
      expect(parsed.isExternalActive, isTrue);
      expect(parsed.activeDeviceName, 'Sony WH-1000XM5');
      expect(parsed.activeDevice.kind, AudioOutputDeviceKind.bluetooth);
      expect(parsed.devices, hasLength(2));
      expect(parsed.volume, closeTo(0.65, 0.001));
    });

    test('AudioOutputVisualForm classifies earbuds, headphones, speakers, USB DAC, and phone', () {
      expect(
        AudioOutputVisualForm.detect(
          const AudioOutputDevice(
            id: 1,
            name: 'JBL Wave Beam 2',
            kind: AudioOutputDeviceKind.bluetooth,
          ),
        ),
        AudioOutputVisualForm.earbuds,
      );
      expect(
        AudioOutputVisualForm.detect(
          const AudioOutputDevice(
            id: 2,
            name: 'Sony WH-1000XM5',
            kind: AudioOutputDeviceKind.bluetooth,
          ),
        ),
        AudioOutputVisualForm.headphones,
      );
      expect(
        AudioOutputVisualForm.detect(
          const AudioOutputDevice(
            id: 3,
            name: 'JBL Flip 6',
            kind: AudioOutputDeviceKind.bluetooth,
          ),
        ),
        AudioOutputVisualForm.portableSpeaker,
      );
      expect(
        AudioOutputVisualForm.detect(
          const AudioOutputDevice(
            id: 4,
            name: 'FiiO KA11',
            kind: AudioOutputDeviceKind.usb,
          ),
        ),
        AudioOutputVisualForm.usbDac,
      );
      expect(
        AudioOutputVisualForm.detect(AudioOutputState.defaultPhoneDevice),
        AudioOutputVisualForm.phone,
      );
    });

    testWidgets(
      'Mini-player shows exact connected Bluetooth device name and switches output in ConnectDeviceSheet',
      (tester) async {
        const track = MediaTrack(
          id: 'ytm_anyone',
          videoId: 'anyone12345',
          title: 'Anyone',
          artist: 'Justin Bieber',
          provider: TrackProvider.ytmusic,
          durationSec: 190,
        );

        const btDevice = AudioOutputDevice(
          id: 42,
          name: 'Sony WH-1000XM5',
          subtitle: 'Bluetooth · 48 kHz',
          kind: AudioOutputDeviceKind.bluetooth,
          isActive: true,
          isExternal: true,
        );
        const phoneDevice = AudioOutputDevice(
          id: 1,
          name: 'This phone',
          subtitle: 'Pixel 9 Pro',
          kind: AudioOutputDeviceKind.speaker,
          isActive: false,
          isExternal: false,
        );

        final outputNotifier = _TestAudioOutputNotifier(
          const AudioOutputState(
            devices: [btDevice, phoneDevice],
            activeDeviceId: 42,
            volume: 0.72,
            isSupported: true,
          ),
        );

        final container = ProviderContainer(
          overrides: [
            onboardingCompletedProvider.overrideWith(
              (ref) => OnboardingNotifier(initialValue: true),
            ),
            audioOutputProvider.overrideWith((ref) => outputNotifier),
            audioControllerProvider.overrideWith(
              (ref) => _TestAudioController(
                const PlaybackState(
                  currentTrack: track,
                  queue: [track],
                  queueIndex: 0,
                  isPlaying: false,
                  duration: Duration(seconds: 190),
                ),
              ),
            ),
            pulseFeedProvider.overrideWith(
              (ref) async => const PulseFeedData(
                ytmShelves: [
                  MusicShelf(
                    title: 'Quick picks',
                    subtitle: 'YOUTUBE MUSIC',
                    tracks: [track],
                  ),
                ],
                soundCloudTrending: [],
                serverVaultTracks: [],
                isFromLiveServer: true,
                source: PreferredSoundSource.ytMusic,
              ),
            ),
          ],
        );
        addTearDown(container.dispose);

        await tester.pumpWidget(
          UncontrolledProviderScope(
            container: container,
            child: const SkiftApp(),
          ),
        );
        await tester.pumpAndSettle();

        // Mini-player keeps artist below title and shows the Connect icon button
        expect(find.byKey(const Key('mini_player_connect_device')), findsOneWidget);
        expect(find.text('Justin Bieber'), findsWidgets);
        expect(find.text('Sony WH-1000XM5'), findsNothing);

        // Open ConnectDeviceSheet from mini-player Connect button
        await tester.tap(find.byKey(const Key('mini_player_connect_device')));
        await tester.pump();
        await tester.pump(const Duration(milliseconds: 32));
        final panel = find.byKey(const Key('connect_device_sheet'));
        expect(find.descendant(of: panel, matching: find.byType(BackdropFilter)),
            findsWidgets);
        expect(
          find.ancestor(of: panel, matching: find.byWidgetPredicate((widget) =>
              widget is FadeTransition && widget.opacity.value < 1 ||
              widget is Opacity && widget.opacity < 1)),
          findsNothing,
        );
        await tester.pumpAndSettle();

        expect(find.byKey(const Key('connect_device_sheet')), findsOneWidget);
        expect(find.text('Connect to a device'), findsOneWidget);
        expect(find.byKey(const Key('connect_active_device_name')), findsOneWidget);
        expect(find.byKey(const Key('connect_device_row_1')), findsOneWidget);
        expect(find.text('This phone'), findsOneWidget);

        // Switch audio output to "This phone"
        await tester.tap(find.byKey(const Key('connect_device_row_1')));
        await tester.pumpAndSettle();

        expect(outputNotifier.state.activeDeviceName, 'This phone');
        expect(outputNotifier.state.isExternalActive, isFalse);
        expect(find.byKey(const Key('connect_device_row_42')), findsOneWidget);

        // Switch back to Sony WH-1000XM5, close floating modal via Done button (no close X button)
        await tester.tap(find.byKey(const Key('connect_device_row_42')));
        await tester.pumpAndSettle();
        expect(find.byKey(const Key('connect_device_close_btn')), findsNothing);
        expect(find.byKey(const Key('connect_device_done_btn')), findsOneWidget);
        expect(find.text('Done'), findsOneWidget);
        await tester.tap(find.byKey(const Key('connect_device_done_btn')));
        await tester.pumpAndSettle();

        // Ensure Horizon player appearance is active, then expand Now Playing
        await container
            .read(appSettingsProvider.notifier)
            .setPlayerAppearance(MusicPlayerAppearance.horizonNoir);
        await tester.tap(find.byKey(const Key('mini_player_bar')));
        await tester.pumpAndSettle();

        expect(
          find.byKey(const Key('horizon_connected_device_indicator')),
          findsOneWidget,
        );
        expect(
          find.byKey(const Key('horizon_connected_device_name')),
          findsOneWidget,
        );
        expect(find.text('Sony WH-1000XM5'), findsOneWidget);

        // Tapping the Horizon "<icon> device name" indicator opens ConnectDeviceSheet
        await tester.tap(
          find.byKey(const Key('horizon_connected_device_indicator')),
        );
        await tester.pumpAndSettle();
        expect(find.byKey(const Key('connect_device_sheet')), findsOneWidget);

        // Precise volume toggle enables ±1% step controls and steps by exactly +1 / -1
        expect(find.byKey(const Key('connect_precise_volume_row')), findsOneWidget);
        expect(find.byKey(const Key('connect_precise_vol_plus_btn')), findsNothing);
        await tester.tap(find.byKey(const Key('connect_precise_volume_row')));
        await tester.pumpAndSettle();

        expect(outputNotifier.state.preciseVolumeEnabled, isTrue);
        // Verify enabled switch stays bright green with a white thumb (not dark/black)
        final switchFinder =
            find.byKey(const Key('connect_precise_volume_switch'));
        final switchDecorations = tester
            .widgetList<DecoratedBox>(
              find.descendant(
                of: switchFinder,
                matching: find.byType(DecoratedBox),
              ),
            )
            .map((b) => b.decoration)
            .whereType<BoxDecoration>()
            .map((d) => d.color)
            .whereType<Color>()
            .toList();
        expect(switchDecorations, contains(const Color(0xFFFFFFFF)));
        expect(
          switchDecorations.any((c) => c.computeLuminance() < 0.05),
          isFalse,
        );
        expect(find.byKey(const Key('connect_precise_vol_plus_btn')), findsOneWidget);
        expect(find.byKey(const Key('connect_precise_vol_minus_btn')), findsOneWidget);
        expect(find.text('72%'), findsOneWidget);

        await tester.tap(find.byKey(const Key('connect_precise_vol_plus_btn')));
        await tester.pumpAndSettle();
        expect(outputNotifier.state.displayVolumePercent, 73);
        expect(find.text('73%'), findsOneWidget);

        await tester.tap(find.byKey(const Key('connect_precise_vol_minus_btn')));
        await tester.pumpAndSettle();
        expect(outputNotifier.state.displayVolumePercent, 72);

        // Simulating a hardware Volume Up key event pops the floating ±1% HUD pill
        outputNotifier.state = outputNotifier.state.copyWith(
          volume: 0.73,
          preciseVolumePercent: 73,
          hardwareVolumeEventSeq: 1,
        );
        await tester.pump();
        expect(find.byKey(const Key('precise_volume_hud_pill')), findsOneWidget);
        expect(find.byKey(const Key('precise_volume_hud_percent')), findsOneWidget);

        // Auto-hides cleanly after 1.6s
        await tester.pump(const Duration(milliseconds: 1700));
        expect(find.byKey(const Key('precise_volume_hud_pill')), findsNothing);
        expect(tester.takeException(), isNull);
      },
    );
  });
}

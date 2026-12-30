import 'dart:io';
import 'dart:typed_data';

import 'package:flutter/foundation.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:google_fonts/google_fonts.dart';
import 'package:skift_app/app.dart';
import 'package:skift_app/core/audio/skift_audio_controller.dart';
import 'package:skift_app/core/models/home_feed.dart';
import 'package:skift_app/core/models/media_track.dart';
import 'package:skift_app/core/models/player_appearance.dart';
import 'package:skift_app/core/network/direct_soundcloud_client.dart';
import 'package:skift_app/core/network/direct_ytmusic_client.dart';
import 'package:skift_app/core/network/resolved_video_stream.dart';
import 'package:skift_app/core/providers/skift_providers.dart';
import 'package:skift_app/core/theme/skift_theme.dart';
import 'package:skift_app/core/video/skift_video_cache_proxy.dart';
import 'package:skift_app/core/video/skift_video_controller.dart';
import 'package:skift_app/features/player/now_playing_sheet.dart';
import 'package:skift_app/features/player/widgets/video_stage.dart';
import 'package:material_ui/material_ui.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:video_player/video_player.dart';

class _FakeVideoPlayerController extends VideoPlayerController {
  _FakeVideoPlayerController(this.streamUrl)
      : super.networkUrl(Uri.parse(streamUrl));

  final String streamUrl;
  bool disposed = false;
  int playCalls = 0;
  int pauseCalls = 0;
  final List<Duration> seekCalls = <Duration>[];
  double? lastVolume;
  double? lastSpeed;

  @override
  Future<void> initialize() async {
    value = const VideoPlayerValue(
      duration: Duration(minutes: 3, seconds: 40),
      size: Size(1280, 720),
      isInitialized: true,
    );
  }

  @override
  Future<void> play() async {
    playCalls++;
    value = value.copyWith(isPlaying: true);
  }

  @override
  Future<void> pause() async {
    pauseCalls++;
    value = value.copyWith(isPlaying: false);
  }

  @override
  Future<void> seekTo(Duration position) async {
    seekCalls.add(position);
    value = value.copyWith(position: position);
  }

  @override
  Future<void> setVolume(double volume) async {
    lastVolume = volume;
    value = value.copyWith(volume: volume);
  }

  @override
  Future<void> setLooping(bool looping) async {
    value = value.copyWith(isLooping: looping);
  }

  @override
  Future<void> setPlaybackSpeed(double speed) async {
    lastSpeed = speed;
    value = value.copyWith(playbackSpeed: speed);
  }

  @override
  // ignore: must_call_super
  Future<void> dispose() async {
    disposed = true;
    // Skip super.dispose() platform-channel teardown in headless unit tests.
  }
}

class _StubYtMusicClient extends DirectYtMusicClient {
  _StubYtMusicClient({
    this.bundleToReturn,
    this.bundlesByTrackId,
    this.hasVideoToReturn,
  });

  ResolvedVideoBundle? bundleToReturn;
  Map<String, ResolvedVideoBundle>? bundlesByTrackId;
  bool? hasVideoToReturn;
  int resolveCalls = 0;
  int availabilityChecks = 0;

  ResolvedVideoBundle? _bundleFor(MediaTrack track) {
    final mapped = bundlesByTrackId?[track.id];
    if (mapped != null) return mapped;
    return bundleToReturn;
  }

  @override
  Future<
      ({
        bool hasVideo,
        String videoId,
        bool isCounterpart,
        String title,
      })> checkVideoAvailabilityForTrack(
    MediaTrack track, {
    bool forceRefresh = false,
  }) async {
    availabilityChecks++;
    final b = _bundleFor(track);
    final hasVideo = hasVideoToReturn ?? (b != null);
    if (!hasVideo || b == null) {
      return (
        hasVideo: false,
        videoId: '',
        isCounterpart: false,
        title: '',
      );
    }
    return (
      hasVideo: true,
      videoId: b.videoId,
      isCounterpart: b.isCounterpart,
      title: b.videoTitle,
    );
  }

  @override
  Future<ResolvedVideoBundle?> resolveVideoForTrack(
    MediaTrack track, {
    bool bypassCache = false,
  }) async {
    resolveCalls++;
    return _bundleFor(track);
  }
}

class _PassThroughHttpOverrides extends HttpOverrides {}

class _SpyVideoCacheProxy extends SkiftVideoCacheProxy {
  _SpyVideoCacheProxy() : super(cacheDirProvider: () async => Directory.systemTemp);

  final List<({String videoId, int seconds, int height})> prefetchCalls = [];

  @override
  Future<ResolvedVideoStream> preparePlayableStream({
    required String videoId,
    required ResolvedVideoStream stream,
  }) async {
    return stream;
  }

  @override
  Future<bool> prefetchFirstSeconds({
    required String videoId,
    required ResolvedVideoStream stream,
    int durationSec = 0,
    int seconds = 30,
  }) async {
    prefetchCalls.add((videoId: videoId, seconds: seconds, height: stream.height));
    return true;
  }
}

class _FakeAudioController extends SkiftAudioController {
  _FakeAudioController({
    required super.readConfig,
    required super.readFx,
    required super.ytMusicClient,
    required super.soundCloudClient,
    PlaybackState? initialState,
  }) : super(autoHydrateLastPlayed: false) {
    if (initialState != null) {
      state = initialState;
      _posNotifier.value = initialState.position;
    }
  }

  final ValueNotifier<Duration> _posNotifier =
      ValueNotifier<Duration>(Duration.zero);
  final List<String?> counterpartSwitches = <String?>[];
  final List<Duration> seekCalls = <Duration>[];

  @override
  ValueListenable<Duration> get positionListenable => _posNotifier;

  void setTestPlaying(bool playing) {
    state = state.copyWith(isPlaying: playing);
  }

  @override
  Future<void> seek(Duration target) async {
    seekCalls.add(target);
    _posNotifier.value = target;
    state = state.copyWith(position: target);
  }

  @override
  Future<void> togglePlayPause() async {
    state = state.copyWith(isPlaying: !state.isPlaying);
  }

  @override
  Future<void> switchCounterpartVideoAudio(String? counterpartVideoId) async {
    counterpartSwitches.add(counterpartVideoId);
  }

  @override
  void dispose() {
    _posNotifier.dispose();
    super.dispose();
  }
}

ResolvedVideoBundle _sampleBundle({
  String videoId = 'omvVideo1234',
  bool isCounterpart = true,
}) {
  return ResolvedVideoBundle(
    videoId: videoId,
    isCounterpart: isCounterpart,
    videoTitle: 'Sample Official Music Video',
    durationSec: 220,
    streams: const [
      ResolvedVideoStream(
        url: 'https://example.invalid/video_1080p.mp4',
        mimeType: 'video/mp4',
        codec: 'AVC1',
        source: 'innertube:android',
        itag: 137,
        width: 1920,
        height: 1080,
        bitrate: 2800000,
        qualityLabel: '1080p',
        isVideoOnly: true,
      ),
      ResolvedVideoStream(
        url: 'https://example.invalid/video_720p.mp4',
        mimeType: 'video/mp4',
        codec: 'AVC1',
        source: 'innertube:android',
        itag: 136,
        width: 1280,
        height: 720,
        bitrate: 1400000,
        qualityLabel: '720p',
        isVideoOnly: true,
      ),
      ResolvedVideoStream(
        url: 'https://example.invalid/video_360p.mp4',
        mimeType: 'video/mp4',
        codec: 'AVC1',
        source: 'innertube:android',
        itag: 18,
        width: 640,
        height: 360,
        bitrate: 520000,
        qualityLabel: '360p',
        isVideoOnly: false,
      ),
    ],
  );
}

void main() {
  setUpAll(() {
    GoogleFonts.config.allowRuntimeFetching = false;
  });

  setUp(() {
    SharedPreferences.setMockInitialValues(<String, Object>{});
  });

  group('DirectYtMusicClient pure video format & counterpart parsers', () {
    test(
      'parseInnerTubeVideoFormats prioritizes H.264 MP4, keeps HLS fallback, and respects quality/dataSaver',
      () {
        final streams = DirectYtMusicClient.parseInnerTubeVideoFormats(
          const [
            {
              'url': 'https://cdn.example.invalid/vp9_1080.webm',
              'mimeType': 'video/webm; codecs="vp9"',
              'itag': 248,
              'width': 1920,
              'height': 1080,
              'fps': 30,
              'bitrate': 2500000,
              'qualityLabel': '1080p',
            },
            {
              'url': 'https://cdn.example.invalid/avc_720.mp4',
              'mimeType': 'video/mp4; codecs="avc1.4d401f"',
              'itag': 136,
              'width': 1280,
              'height': 720,
              'fps': 30,
              'bitrate': 1400000,
              'qualityLabel': '720p',
            },
            {
              'url': 'https://cdn.example.invalid/avc_480.mp4',
              'mimeType': 'video/mp4; codecs="avc1.4d401e"',
              'itag': 135,
              'width': 854,
              'height': 480,
              'fps': 30,
              'bitrate': 780000,
              'qualityLabel': '480p',
            },
            {
              'url': 'https://cdn.example.invalid/avc_1080.mp4',
              'mimeType': 'video/mp4; codecs="avc1.640028"',
              'itag': 137,
              'width': 1920,
              'height': 1080,
              'fps': 30,
              'bitrate': 2900000,
              'qualityLabel': '1080p',
            },
            {
              'url': 'https://cdn.example.invalid/muxed_360.mp4',
              'mimeType': 'video/mp4; codecs="avc1.42001E, mp4a.40.2"',
              'itag': 18,
              'width': 640,
              'height': 360,
              'fps': 30,
              'bitrate': 500000,
              'qualityLabel': '360p',
            },
            {
              'url': 'https://cdn.example.invalid/audio_only.webm',
              'mimeType': 'audio/webm; codecs="opus"',
              'itag': 251,
              'bitrate': 160000,
            },
          ],
          source: 'innertube:android',
          ua: DirectYtMusicClient.androidUa,
          hlsManifestUrl: 'https://cdn.example.invalid/master.m3u8',
        );

        // Audio-only stream is excluded; 5 video streams + 1 HLS fallback
        expect(streams.length, 6);
        expect(streams.first.itag, 137);
        expect(streams.first.codec, 'AVC1');
        expect(streams.first.isVideoOnly, isTrue);
        expect(streams.last.isHls, isTrue);

        final bundle = ResolvedVideoBundle(
          videoId: 'abc12345678',
          streams: streams,
        );

        // Slow-network-friendly Auto defaults to 480p before bandwidth > 5.5 Mbps
        expect(
          bundle.pickBestStream(preference: VideoQualityPreference.auto)?.itag,
          135,
        );
        // Slow internet (< 3 Mbps) drops to 360p for instant playback
        expect(
          bundle
              .pickBestStream(
                preference: VideoQualityPreference.auto,
                estimatedMbps: 2.2,
              )
              ?.itag,
          18,
        );
        // Fast Wi-Fi (>= 5.5 Mbps) upgrades Auto to 720p
        expect(
          bundle
              .pickBestStream(
                preference: VideoQualityPreference.auto,
                estimatedMbps: 9.5,
              )
              ?.itag,
          136,
        );
        // Explicit 1080p selects itag 137
        expect(
          bundle.pickBestStream(preference: VideoQualityPreference.p1080)?.itag,
          137,
        );
        // Data saver caps at 360p
        expect(
          bundle
              .pickBestStream(
                preference: VideoQualityPreference.auto,
                dataSaver: true,
              )
              ?.itag,
          18,
        );
        expect(
          bundle.availablePreferences,
          containsAll(<VideoQualityPreference>[
            VideoQualityPreference.auto,
            VideoQualityPreference.p1080,
            VideoQualityPreference.p720,
            VideoQualityPreference.p480,
            VideoQualityPreference.p360,
          ]),
        );
      },
    );

    test(
      'parseCounterpartVideoInfo extracts official OMV counterpart for ATV song and preserves existing OMV',
      () {
        final nextPayload = <String, dynamic>{
          'contents': {
            'playlistPanelVideoWrapperRenderer': {
              'primaryRenderer': {
                'playlistPanelVideoRenderer': {
                  'videoId': 'songAtv1234',
                  'title': {'runs': [{'text': 'Blinding Lights'}]},
                  'navigationEndpoint': {
                    'watchEndpoint': {
                      'watchEndpointMusicSupportedConfigs': {
                        'watchEndpointMusicConfig': {
                          'musicVideoType': 'MUSIC_VIDEO_TYPE_ATV',
                        },
                      },
                    },
                  },
                },
              },
              'counterpart': [
                {
                  'counterpartRenderer': {
                    'playlistPanelVideoRenderer': {
                      'videoId': 'omvVid56789',
                      'title': {
                        'runs': [
                          {'text': 'Blinding Lights (Official Video)'},
                        ],
                      },
                      'navigationEndpoint': {
                        'watchEndpoint': {
                          'watchEndpointMusicSupportedConfigs': {
                            'watchEndpointMusicConfig': {
                              'musicVideoType': 'MUSIC_VIDEO_TYPE_OMV',
                            },
                          },
                        },
                      },
                    },
                  },
                },
              ],
            },
          },
        };

        final fromSong = DirectYtMusicClient.parseCounterpartVideoInfo(
          nextPayload,
          'songAtv1234',
        );
        expect(fromSong.videoId, 'omvVid56789');
        expect(fromSong.isCounterpart, isTrue);
        expect(fromSong.isAudioTrackOnly, isTrue);
        expect(fromSong.title, 'Blinding Lights (Official Video)');

        // Starting directly on the OMV keeps its own videoId without flagging counterpart switch
        final fromOmv = DirectYtMusicClient.parseCounterpartVideoInfo(
          nextPayload,
          'omvVid56789',
        );
        expect(fromOmv.videoId, 'omvVid56789');
        expect(fromOmv.isCounterpart, isFalse);
        expect(fromOmv.isAudioTrackOnly, isFalse);
      },
    );
  });

  group('Settings Video Mode toggle & YT Music player integration', () {
    testWidgets(
      'Settings Video Mode switch toggles cleanly in Profile Menu & App Settings and persists',
      (WidgetTester tester) async {
        tester.view.physicalSize = const Size(360, 740);
        tester.view.devicePixelRatio = 1.0;
        addTearDown(tester.view.reset);

        final container = ProviderContainer(
          overrides: [
            onboardingCompletedProvider.overrideWith(
              (ref) => OnboardingNotifier(initialValue: true),
            ),
            pulseFeedProvider.overrideWith(
              (ref) async => const PulseFeedData(
                ytmShelves: [],
                soundCloudTrending: [],
                serverVaultTracks: [],
                isFromLiveServer: true,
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

        expect(container.read(appSettingsProvider).videoModeEnabled, isTrue);

        // Open Profile Menu -> toggle Video Mode OFF
        await tester.tap(find.byKey(const Key('home_profile_avatar_button')));
        await tester.pumpAndSettle();

        final menuList = find.descendant(
          of: find.byKey(const Key('profile_menu_sheet')),
          matching: find.byType(ListView),
        );
        final profileVideoToggle = find.byKey(
          const Key('setting_video_mode_toggle'),
        );
        await tester.dragUntilVisible(
          profileVideoToggle,
          menuList,
          const Offset(0, -160),
        );
        await tester.pumpAndSettle();
        await tester.tap(profileVideoToggle);
        await tester.pumpAndSettle();
        expect(container.read(appSettingsProvider).videoModeEnabled, isFalse);

        // Scroll back up to App Settings and turn Video Mode ON via SwitchListTile
        final appSettingsRow = find.byKey(
          const Key('profile_app_settings_item'),
        );
        await tester.dragUntilVisible(
          appSettingsRow,
          menuList,
          const Offset(0, 180),
        );
        await tester.pumpAndSettle();
        await tester.tap(appSettingsRow);
        await tester.pumpAndSettle();

        final settingsList = find.descendant(
          of: find.byKey(const Key('app_settings_sheet')),
          matching: find.byType(ListView),
        );
        final playbackBtn = find.byKey(
          const Key('settings_section_playback_btn'),
        );
        await tester.dragUntilVisible(
          playbackBtn,
          settingsList,
          const Offset(0, -180),
        );
        await tester.pumpAndSettle();
        await tester.tap(playbackBtn);
        await tester.pumpAndSettle();

        final sheetVideoToggle = find.byKey(
          const Key('settings_sheet_video_mode_toggle'),
        );
        await tester.ensureVisible(sheetVideoToggle);
        await tester.pumpAndSettle();
        await tester.tap(sheetVideoToggle);
        await tester.pumpAndSettle();
        expect(container.read(appSettingsProvider).videoModeEnabled, isTrue);
        expect(tester.takeException(), isNull);
      },
    );

    testWidgets(
      'Classic supports quality, fullscreen and switching to Mixify during video playback',
      (WidgetTester tester) async {
        tester.view.physicalSize = const Size(360, 740);
        tester.view.devicePixelRatio = 1.0;
        addTearDown(tester.view.reset);

        const songTrack = MediaTrack(
          id: 'ytm_songAtv1234',
          videoId: 'songAtv1234',
          title: 'Starboy',
          artist: 'The Weeknd',
          provider: TrackProvider.ytmusic,
          durationSec: 220,
        );

        final stubYtm = _StubYtMusicClient(
          bundleToReturn: _sampleBundle(
            videoId: 'omvVid56789',
            isCounterpart: true,
          ),
        );
        final createdControllers = <_FakeVideoPlayerController>[];
        late _FakeAudioController fakeAudio;

        final container = ProviderContainer(
          overrides: [
            directYtMusicClientProvider.overrideWithValue(stubYtm),
            // The fake video surface has no disk cache to hydrate.
            videoCacheProxyProvider.overrideWithValue(null),
            videoControllerFactoryProvider.overrideWithValue((stream) {
              final ctrl = _FakeVideoPlayerController(stream.url);
              createdControllers.add(ctrl);
              return ctrl;
            }),
            videoSurfaceBuilderProvider.overrideWithValue(
              (controller) => const ColoredBox(
                key: Key('fake_video_surface'),
                color: Colors.black,
                child: FractionallySizedBox(
                  heightFactor: 0.75,
                  child: ColoredBox(
                    key: Key('active_picture'),
                    color: Colors.deepPurple,
                  ),
                ),
              ),
            ),
            audioControllerProvider.overrideWith((ref) {
              fakeAudio = _FakeAudioController(
                readConfig: () => ref.read(appConfigProvider),
                readFx: () => ref.read(audioFxProvider),
                ytMusicClient: stubYtm,
                soundCloudClient: DirectSoundCloudClient(),
                initialState: const PlaybackState(
                  currentTrack: songTrack,
                  queue: [songTrack],
                  queueIndex: 0,
                  isPlaying: true,
                  position: Duration(seconds: 42),
                  duration: Duration(seconds: 220),
                ),
              );
              return fakeAudio;
            }),
          ],
        );
        addTearDown(container.dispose);

        await tester.pumpWidget(
          UncontrolledProviderScope(
            container: container,
            child: MaterialApp(
              theme: SkiftTheme.dark(),
              home: const NowPlayingSheet(),
            ),
          ),
        );
        await tester.pumpAndSettle();

        // 1. Centered Song | Video pill is visible by default (videoModeEnabled == true)
        //    and top-bar Style & Appearance buttons are icon-only.
        expect(
          find.byKey(const Key('now_playing_song_video_toggle')),
          findsOneWidget,
        );
        expect(find.byKey(const Key('now_playing_style_pill')), findsOneWidget);
        expect(
          find.byKey(const Key('classic_player_appearance_button')),
          findsOneWidget,
        );
        expect(find.text('Style'), findsNothing);
        expect(find.text('Player appearance'), findsNothing);
        expect(find.byKey(const Key('now_playing_video_stage')), findsNothing);

        // Keep fake playback active after initial AudioPlayer idle stream settles
        fakeAudio.setTestPlaying(true);
        await tester.pump();

        // 2. Tap "Video" -> switches to 16:9 video stage, mutes video controller,
        //    seeks to audio position (42s), plays in sync, aligns counterpart audio,
        //    and renders clean video without upper-left VIDEO badge or duplicate transport controls
        await tester.tap(find.byKey(const Key('now_playing_mode_video_button')));
        await tester.pump();
        await tester.pump(const Duration(milliseconds: 350));

        expect(
          find.byKey(const Key('now_playing_video_stage')),
          findsOneWidget,
        );
        expect(find.byKey(const Key('fake_video_surface')), findsOneWidget);
        expect(find.text('VIDEO'), findsNothing);
        expect(find.text('OFFICIAL VIDEO'), findsNothing);
        expect(
          find.byKey(const Key('video_stage_play_pause_button')),
          findsNothing,
        );
        expect(createdControllers.length, 1);
        expect(createdControllers.first.lastVolume, 0.0);
        expect(createdControllers.first.seekCalls.first, const Duration(seconds: 42));
        expect(createdControllers.first.playCalls, greaterThanOrEqualTo(1));
        expect(fakeAudio.counterpartSwitches, contains('omvVid56789'));

        // 3. Switch resolution via quality picker to 1080p
        await tester.tap(find.byKey(const Key('video_stage_quality_button')));
        await tester.pumpAndSettle();
        await tester.tap(find.byKey(const Key('video_quality_option_p1080')));
        await tester.pump();
        await tester.pump(const Duration(milliseconds: 350));
        expect(
          container.read(videoModeProvider).qualityPreference,
          VideoQualityPreference.p1080,
        );
        expect(
          container.read(videoModeProvider).activeStream?.height,
          1080,
        );

        // 4. Open landscape fullscreen player & exit cleanly
        await tester.tap(find.byKey(const Key('video_stage_fullscreen_button')));
        await tester.pump();
        await tester.pump(const Duration(milliseconds: 300));
        expect(
          find.byKey(const Key('fullscreen_video_player_page')),
          findsOneWidget,
        );
        expect(container.read(videoModeProvider).isFullscreen, isTrue);

        await tester.tap(find.byKey(const Key('fullscreen_video_exit_button')));
        await tester.pump();
        await tester.pump(const Duration(milliseconds: 300));
        expect(
          find.byKey(const Key('fullscreen_video_player_page')),
          findsNothing,
        );
        expect(container.read(videoModeProvider).isFullscreen, isFalse);

        // 5. Mixify crops the encoded bars before blending into one backdrop.
        await container
            .read(appSettingsProvider.notifier)
            .setClassicPlayerStyle(ClassicPlayerStyle.mixify);
        tester.view.padding = const FakeViewPadding(top: 32, bottom: 16);
        final quality = find.byKey(const Key('video_stage_quality_button'));
        final fullscreen = find.byKey(
          const Key('video_stage_fullscreen_button'),
        );
        for (final size in const [
          Size(320, 640),
          Size(360, 800),
          Size(414, 920),
        ]) {
          tester.view.physicalSize = size;
          await tester.pump();
          await tester.pump(const Duration(milliseconds: 350));
          expect(tester.takeException(), isNull);
          expect(
            tester.getSize(find.byType(MixifyVideoBackdrop)),
            size,
          );
          final fade = find.byType(MixifyVideoFade);
          final stage = tester.getRect(fade);
          final picture = tester.getRect(
            find.descendant(
              of: fade,
              matching: find.byKey(const Key('active_picture')),
            ),
          );
          expect(stage.top, 0);
          expect(picture.top, lessThan(stage.top));
          expect(picture.bottom, greaterThan(stage.bottom));
          final title = tester.getRect(
            find.byKey(const Key('now_playing_track_title')),
          );
          expect(title.top, inInclusiveRange(stage.height * 0.90, stage.bottom));
          final picker = tester.getRect(quality);
          final expand = tester.getRect(fullscreen);
          final sidebar = tester.getRect(
            find.byKey(const Key('classic_right_sidebar')),
          );
          expect(picker.top, greaterThanOrEqualTo(32));
          expect(picker.height, greaterThanOrEqualTo(48));
          expect(expand.size.shortestSide, greaterThanOrEqualTo(48));
          expect(expand.center.dy, picker.center.dy);
          expect(expand.center.dy, closeTo(sidebar.center.dy, 2));
          expect(expand.left, greaterThanOrEqualTo(picker.right));
          expect(expand.right, lessThan(sidebar.left));
          expect(quality.hitTestable(), findsOneWidget);
          expect(fullscreen.hitTestable(), findsOneWidget);
          expect(
            find.byKey(const Key('now_playing_heart_button')).hitTestable(),
            findsOneWidget,
          );
        }
        await tester.tap(quality);
        await tester.pumpAndSettle();
        await tester.tap(find.byKey(const Key('video_quality_option_auto')));
        await tester.pump();
        await tester.pump(const Duration(milliseconds: 350));
        expect(find.textContaining('Auto · '), findsOneWidget);
        tester.view.physicalSize = const Size(320, 640);
        await tester.pump();
        expect(
          tester.getRect(fullscreen).right,
          lessThan(tester.getRect(find.byKey(const Key('classic_right_sidebar'))).left),
        );
        await tester.tap(fullscreen);
        await tester.pump();
        await tester.pump(const Duration(milliseconds: 300));
        expect(container.read(videoModeProvider).isFullscreen, isTrue);
        await tester.tap(find.byKey(const Key('fullscreen_video_exit_button')));
        await tester.pump();
        await tester.pump(const Duration(milliseconds: 300));
        expect(container.read(videoModeProvider).isFullscreen, isFalse);

        final wasPlaying = container.read(audioControllerProvider).isPlaying;
        await tester.tap(find.byKey(const Key('now_playing_play_pause_button')));
        await tester.pump();
        expect(container.read(audioControllerProvider).isPlaying, !wasPlaying);

        // Compact and landscape layouts also use one masked video surface.
        for (final size in const [Size(360, 440), Size(800, 360)]) {
          tester.view.physicalSize = size;
          await tester.pump();
          await tester.pump(const Duration(milliseconds: 350));
          expect(tester.takeException(), isNull);
          expect(find.byType(MixifyVideoFade), findsOneWidget);
          expect(find.byKey(const Key('now_playing_video_stage')), findsOneWidget);
          expect(tester.getSize(find.byType(MixifyVideoBackdrop)), size);
        }
        tester.view.physicalSize = const Size(360, 740);
        await tester.pump();

        // 6. Disabling Video Mode in Settings immediately reverts to Song mode,
        //    restores Song audio (null counterpart), and hides the Song | Video pill
        await container
            .read(appSettingsProvider.notifier)
            .setVideoModeEnabled(false);
        await tester.pump();
        await tester.pump(const Duration(milliseconds: 350));

        expect(container.read(videoModeProvider).isVideoMode, isFalse);
        expect(
          find.byKey(const Key('now_playing_song_video_toggle')),
          findsNothing,
        );
        expect(find.byKey(const Key('now_playing_video_stage')), findsNothing);
        expect(fakeAudio.counterpartSwitches.last, isNull);
        expect(tester.takeException(), isNull);
      },
    );

    testWidgets(
      'Audio-only Song without linked YT Music video disables Video option without searching',
      (WidgetTester tester) async {
        tester.view.physicalSize = const Size(360, 740);
        tester.view.devicePixelRatio = 1.0;
        addTearDown(tester.view.reset);

        const audioOnlySong = MediaTrack(
          id: 'ytm_atvOnly9999',
          videoId: 'atvOnly9999',
          title: 'Deep Album Cut',
          artist: 'Studio Artist',
          provider: TrackProvider.ytmusic,
          durationSec: 195,
        );

        final stubYtm = _StubYtMusicClient(
          bundleToReturn: null,
          hasVideoToReturn: false,
        );

        final container = ProviderContainer(
          overrides: [
            directYtMusicClientProvider.overrideWithValue(stubYtm),
            videoCacheProxyProvider.overrideWithValue(_SpyVideoCacheProxy()),
            audioControllerProvider.overrideWith((ref) {
              return _FakeAudioController(
                readConfig: () => ref.read(appConfigProvider),
                readFx: () => ref.read(audioFxProvider),
                ytMusicClient: stubYtm,
                soundCloudClient: DirectSoundCloudClient(),
                initialState: const PlaybackState(
                  currentTrack: audioOnlySong,
                  queue: [audioOnlySong],
                  queueIndex: 0,
                  isPlaying: true,
                ),
              );
            }),
          ],
        );
        addTearDown(container.dispose);

        await tester.pumpWidget(
          UncontrolledProviderScope(
            container: container,
            child: MaterialApp(
              theme: SkiftTheme.dark(),
              home: const NowPlayingSheet(),
            ),
          ),
        );
        await tester.pumpAndSettle();

        expect(container.read(videoModeProvider).trackHasVideo, isFalse);

        // Video segment is disabled (non-interactive) — tapping it keeps Song mode
        // and never triggers video stream resolution or search.
        await tester.tap(find.byKey(const Key('now_playing_mode_video_button')));
        await tester.pumpAndSettle();

        expect(container.read(videoModeProvider).isVideoMode, isFalse);
        expect(find.byKey(const Key('now_playing_video_stage')), findsNothing);
        expect(stubYtm.resolveCalls, 0);
        expect(tester.takeException(), isNull);
      },
    );

    testWidgets(
      'Video option is disabled for Live Radio tracks',
      (WidgetTester tester) async {
        tester.view.physicalSize = const Size(360, 740);
        tester.view.devicePixelRatio = 1.0;
        addTearDown(tester.view.reset);

        const radioTrack = MediaTrack(
          id: 'radio_1',
          title: 'Lofi Girl Radio',
          artist: 'Live Stream',
          provider: TrackProvider.radio,
          isLive: true,
        );

        final container = ProviderContainer(
          overrides: [
            audioControllerProvider.overrideWith((ref) {
              return _FakeAudioController(
                readConfig: () => ref.read(appConfigProvider),
                readFx: () => ref.read(audioFxProvider),
                ytMusicClient: _StubYtMusicClient(),
                soundCloudClient: DirectSoundCloudClient(),
                initialState: const PlaybackState(
                  currentTrack: radioTrack,
                  queue: [radioTrack],
                  queueIndex: 0,
                  isPlaying: true,
                ),
              );
            }),
          ],
        );
        addTearDown(container.dispose);

        await tester.pumpWidget(
          UncontrolledProviderScope(
            container: container,
            child: MaterialApp(
              theme: SkiftTheme.dark(),
              home: const NowPlayingSheet(),
            ),
          ),
        );
        await tester.pumpAndSettle();

        await tester.tap(find.byKey(const Key('now_playing_mode_video_button')));
        await tester.pumpAndSettle();

        expect(container.read(videoModeProvider).isVideoMode, isFalse);
        expect(find.byKey(const Key('now_playing_video_stage')), findsNothing);
        expect(tester.takeException(), isNull);
      },
    );
  });

  group('Video disk caching proxy, warm keep-alive, and 30s queue prefetch', () {
    test(
      'SkiftVideoCacheProxy caches first 30s on disk, serves 5x repeats with zero extra upstream requests, and streams/caches beyond 30s',
      () async {
        // TestWidgetsFlutterBinding overrides HttpClient globally to return 400;
        // bypass that stub with a null HttpOverrides so real 127.0.0.1 loopback works.
        await HttpOverrides.runWithHttpOverrides(() async {
        // Synthetic 1.4 MB payload with deterministic byte pattern
        const totalSize = 1400 * 1024;
        final payload = Uint8List(totalSize);
        for (var i = 0; i < totalSize; i++) {
          payload[i] = (i * 31 + 7) & 0xFF;
        }

        var upstreamRequests = 0;
        final upstream = await HttpServer.bind(InternetAddress.loopbackIPv4, 0);
        addTearDown(() => upstream.close(force: true));

        upstream.listen((req) async {
          upstreamRequests++;
          final range = req.headers.value(HttpHeaders.rangeHeader);
          var start = 0;
          var end = totalSize - 1;
          if (range != null && range.startsWith('bytes=')) {
            final parts = range.substring(6).split('-');
            start = int.parse(parts[0]);
            if (parts.length > 1 && parts[1].isNotEmpty) {
              end = int.parse(parts[1]).clamp(start, totalSize - 1);
            }
          }
          req.response.statusCode = HttpStatus.partialContent;
          req.response.headers
              .set(HttpHeaders.contentTypeHeader, 'video/mp4');
          req.response.headers.set(
            HttpHeaders.contentRangeHeader,
            'bytes $start-$end/$totalSize',
          );
          req.response.headers
              .set(HttpHeaders.contentLengthHeader, end - start + 1);
          req.response.add(payload.sublist(start, end + 1));
          await req.response.close();
        });

        final tempDir =
            await Directory.systemTemp.createTemp('skift_vid_cache_test_');
        addTearDown(() async {
          if (await tempDir.exists()) {
            await tempDir.delete(recursive: true);
          }
        });

        final proxy = SkiftVideoCacheProxy(
          cacheDirProvider: () async => tempDir,
        );
        addTearDown(proxy.dispose);

        final stream = ResolvedVideoStream(
          url: 'http://127.0.0.1:${upstream.port}/video.mp4',
          mimeType: 'video/mp4',
          codec: 'AVC1',
          source: 'test',
          itag: 135,
          width: 854,
          height: 480,
          bitrate: 240000,
          contentLength: totalSize,
        );

        // 1. Prefetch first 30 seconds (~900 KB clamped minimum + 64 KB tail)
        final prefetched = await proxy.prefetchFirstSeconds(
          videoId: 'cacheVid001',
          stream: stream,
          durationSec: 180,
          seconds: 30,
        );
        expect(prefetched, isTrue);
        expect(proxy.cachedPrefixBytes('cacheVid001', stream), greaterThanOrEqualTo(900 * 1024));
        final requestsAfterPrefetch = upstreamRequests;
        expect(requestsAfterPrefetch, greaterThan(0));

        final playable = await proxy.preparePlayableStream(
          videoId: 'cacheVid001',
          stream: stream,
        );
        expect(playable.url, startsWith('http://127.0.0.1:'));

        final client = HttpClient();
        addTearDown(() => client.close(force: true));

        Future<Uint8List> fetchRange(int start, int end) async {
          final req = await client.getUrl(Uri.parse(playable.url));
          req.headers.set(HttpHeaders.rangeHeader, 'bytes=$start-$end');
          final res = await req.close();
          expect(res.statusCode, HttpStatus.partialContent);
          final builder = BytesBuilder(copy: false);
          await for (final chunk in res) {
            builder.add(chunk);
          }
          return builder.takeBytes();
        }

        // 2. Simulate repeating the video 5x + Song<->Video switching -> ZERO upstream hits!
        for (var repeat = 0; repeat < 5; repeat++) {
          final got = await fetchRange(0, 400000);
          expect(got, payload.sublist(0, 400001));
        }
        // Tail MP4 index is also served with zero upstream hits
        final tail = await fetchRange(totalSize - 4096, totalSize - 1);
        expect(tail, payload.sublist(totalSize - 4096, totalSize));
        expect(upstreamRequests, requestsAfterPrefetch);

        // 3. Active playback continues past 30s -> streams & caches remaining bytes!
        final mid = await fetchRange(1000000, 1200000);
        expect(mid, payload.sublist(1000000, 1200001));
        final requestsAfterMid = upstreamRequests;
        expect(requestsAfterMid, greaterThan(requestsAfterPrefetch));

        // Reading that same post-30s slice again hits disk cache (0 upstream hits)
        final midRepeat = await fetchRange(1000000, 1200000);
        expect(midRepeat, payload.sublist(1000000, 1200001));
        expect(upstreamRequests, requestsAfterMid);
        }, _PassThroughHttpOverrides(),);
      },
    );

    test(
      'Warm controller avoids preloader on Video->Song->Video, auto-caches 30s for active & next track, and swaps standby video instantly on track end',
      () async {
        const track1 = MediaTrack(
          id: 'ytm_trackOne001',
          videoId: 'trackOne001',
          title: 'Track One',
          artist: 'Artist A',
          provider: TrackProvider.ytmusic,
          durationSec: 200,
        );
        const track2 = MediaTrack(
          id: 'ytm_trackTwo002',
          videoId: 'trackTwo002',
          title: 'Track Two',
          artist: 'Artist B',
          provider: TrackProvider.ytmusic,
          durationSec: 210,
        );

        final bundle1 = _sampleBundle(
          videoId: 'trackOne001',
          isCounterpart: false,
        );
        final bundle2 = _sampleBundle(
          videoId: 'trackTwo002',
          isCounterpart: false,
        );
        final stubYtm = _StubYtMusicClient(
          bundlesByTrackId: {
            track1.id: bundle1,
            track2.id: bundle2,
          },
        );
        final spyProxy = _SpyVideoCacheProxy();
        final created = <_FakeVideoPlayerController>[];

        MediaTrack? activeTrack = track1;
        MediaTrack? upcomingTrack = track2;
        var audioPos = const Duration(seconds: 15);

        final videoCtrl = SkiftVideoController(
          ytMusicClient: stubYtm,
          readCurrentTrack: () => activeTrack,
          readUpcomingTrack: () => upcomingTrack,
          readAudioIsPlaying: () => true,
          readAudioPosition: () => audioPos,
          readPlaybackSpeed: () => 1.0,
          readVideoModeEnabled: () => true,
          readOfflineMode: () => false,
          readCellularDataSaver: () => false,
          switchCounterpartAudio: (_) async {},
          cacheProxy: spyProxy,
          controllerFactory: (stream) {
            final c = _FakeVideoPlayerController(stream.url);
            created.add(c);
            return c;
          },
        );
        addTearDown(videoCtrl.dispose);

        // Wait for the scheduled work itself. Under a loaded test runner
        // an 800 ms timer can expire before the second callback runs.
        Future<void> waitForPlayback(bool Function() ready) async {
          final elapsed = Stopwatch()..start();
          while (!ready() && elapsed.elapsed < const Duration(seconds: 5)) {
            await Future<void>.delayed(const Duration(milliseconds: 20));
          }
        }
        await waitForPlayback(
          () => spyProxy.prefetchCalls.any((c) => c.videoId == 'trackTwo002'),
        );
        expect(
          spyProxy.prefetchCalls.any(
            (c) => c.videoId == 'trackOne001' && c.seconds == 30,
          ),
          isTrue,
        );
        expect(
          spyProxy.prefetchCalls.any(
            (c) => c.videoId == 'trackTwo002' && c.seconds == 30,
          ),
          isTrue,
        );

        // Switch Song -> Video on track 1
        await videoCtrl.switchToVideo();
        expect(videoCtrl.state.isVideoMode, isTrue);
        expect(videoCtrl.state.isReady, isTrue);
        expect(created.length, 1);

        // Allow standby controller for next track (track 2) to warm up
        await waitForPlayback(() => created.length >= 2);
        expect(created.length, 2); // track 1 active + track 2 warm standby

        // Switch Video -> Song -> Video 3 times on track 1: ZERO new controllers, ZERO preloader!
        for (var i = 0; i < 3; i++) {
          await videoCtrl.switchToSong();
          expect(videoCtrl.state.isVideoMode, isFalse);
          expect(created.first.disposed, isFalse);

          audioPos = Duration(seconds: 25 + i * 10);
          await videoCtrl.switchToVideo();
          expect(videoCtrl.state.isVideoMode, isTrue);
          expect(videoCtrl.state.isReady, isTrue);
          expect(videoCtrl.state.isResolving, isFalse);
        }
        expect(created.length, 2); // Still ONLY track 1 + standby track 2!

        // Track 1 finishes -> audio advances to Track 2:
        // Standby controller swaps in INSTANTANEOUSLY with zero reload!
        activeTrack = track2;
        upcomingTrack = null;
        audioPos = Duration.zero;
        videoCtrl.onTrackChanged(track2);

        expect(videoCtrl.state.isVideoMode, isTrue);
        expect(videoCtrl.state.isReady, isTrue);
        expect(videoCtrl.state.isResolving, isFalse);
        expect(videoCtrl.state.boundTrackId, track2.id);
        expect(videoCtrl.videoController, same(created[1]));
      },
    );

    testWidgets(
      'Classic uses the app canvas until Adaptive Player Theme is enabled in Appearance',
      (WidgetTester tester) async {
        tester.view.physicalSize = const Size(360, 740);
        tester.view.devicePixelRatio = 1.0;
        addTearDown(tester.view.reset);

        const songTrack = MediaTrack(
          id: 'ytm_themeTest1',
          videoId: 'themeTest11',
          title: 'Theme Toggle Track',
          artist: 'Skift Artist',
          provider: TrackProvider.ytmusic,
          durationSec: 180,
        );

        final container = ProviderContainer(
          overrides: [
            videoCacheProxyProvider.overrideWithValue(_SpyVideoCacheProxy()),
            audioControllerProvider.overrideWith((ref) {
              return _FakeAudioController(
                readConfig: () => ref.read(appConfigProvider),
                readFx: () => ref.read(audioFxProvider),
                ytMusicClient: _StubYtMusicClient(),
                soundCloudClient: DirectSoundCloudClient(),
                initialState: const PlaybackState(
                  currentTrack: songTrack,
                  queue: [songTrack],
                  queueIndex: 0,
                  isPlaying: true,
                ),
              );
            }),
          ],
        );
        addTearDown(container.dispose);

        await tester.pumpWidget(
          UncontrolledProviderScope(
            container: container,
            child: MaterialApp(
              theme: SkiftTheme.dark(),
              home: const NowPlayingSheet(),
            ),
          ),
        );
        await tester.pumpAndSettle();

        // 1. Default: playerAdaptiveColor is false -> solid app UI dark canvas
        expect(container.read(appSettingsProvider).playerAdaptiveColor, isFalse);
        final defaultFill = tester.widget<AnimatedContainer>(
          find.byKey(const Key('now_playing_backdrop_fill')),
        );
        final defaultDeco = defaultFill.decoration! as BoxDecoration;
        final canvas = tester.element(find.byType(NowPlayingSheet)).tokens.canvas;
        expect(defaultDeco.color, canvas);
        expect(
          (defaultDeco.gradient! as LinearGradient).colors,
          everyElement(canvas),
        );

        // 2. Open Appearance and toggle Adaptive Player Theme ON.
        await tester.tap(
          find.byKey(const Key('classic_player_appearance_button')),
        );
        // Appearance previews animate continuously while the drawer is open.
        await tester.pump();
        await tester.pump(const Duration(milliseconds: 500));

        final adaptiveToggle = find.byKey(
          const Key('appearance_adaptive_player_theme_toggle'),
        );
        expect(adaptiveToggle, findsOneWidget);
        expect(find.text('Matches app UI theme'), findsOneWidget);

        await tester.tap(adaptiveToggle);
        await tester.pump();
        await tester.pump(const Duration(milliseconds: 500));

        expect(container.read(appSettingsProvider).playerAdaptiveColor, isTrue);
        expect(
          find.text('Adapts glow & backdrop to track cover color'),
          findsOneWidget,
        );

        final adaptiveFill = tester.widget<AnimatedContainer>(
          find.byKey(const Key('now_playing_backdrop_fill')),
        );
        final adaptiveDeco = adaptiveFill.decoration! as BoxDecoration;
        expect(adaptiveDeco.color, canvas);
        expect(
          (adaptiveDeco.gradient! as LinearGradient).colors.toSet().length,
          greaterThan(1),
        );

        // 3. Toggle OFF -> returns cleanly to app UI dark canvas
        await tester.tap(adaptiveToggle);
        await tester.pump();
        await tester.pump(const Duration(milliseconds: 500));
        expect(container.read(appSettingsProvider).playerAdaptiveColor, isFalse);

        final revertedFill = tester.widget<AnimatedContainer>(
          find.byKey(const Key('now_playing_backdrop_fill')),
        );
        final revertedDeco = revertedFill.decoration! as BoxDecoration;
        expect(revertedDeco.color, canvas);
        expect(revertedDeco.gradient, defaultDeco.gradient);
        expect(tester.takeException(), isNull);
      },
    );

    testWidgets(
      'Classic video quality picker uses floating frosted modal matching PlayerAppearancePanel',
      (WidgetTester tester) async {
        tester.view.physicalSize = const Size(393, 852);
        tester.view.devicePixelRatio = 1.0;
        addTearDown(tester.view.resetPhysicalSize);
        addTearDown(tester.view.resetDevicePixelRatio);

        const track = MediaTrack(
          id: 'ytm_testVidQual',
          videoId: 'testVidQual',
          title: 'Starboy',
          artist: 'The Weeknd',
          provider: TrackProvider.ytmusic,
          durationSec: 230,
        );
        final bundle = _sampleBundle(videoId: 'testVidQual');

        final fakeVideoCtrl = _FakeVideoController(
          ytMusicClient: DirectYtMusicClient(),
          readCurrentTrack: () => track,
          readAudioIsPlaying: () => false,
          readAudioPosition: () => Duration.zero,
          readPlaybackSpeed: () => 1.0,
          readVideoModeEnabled: () => true,
          readOfflineMode: () => false,
          readCellularDataSaver: () => false,
          switchCounterpartAudio: (_) async {},
        )..setTestState(
            VideoPlaybackState(
              mode: PlayerMediaMode.video,
              availabilityTrackId: track.id,
              trackHasVideo: true,
              isReady: true,
              bundle: bundle,
              activeStream: bundle.streams.last,
              qualityPreference: VideoQualityPreference.auto,
            ),
          );
        final pos = ValueNotifier<Duration>(Duration.zero);
        addTearDown(pos.dispose);

        await tester.pumpWidget(
          ProviderScope(
            overrides: [
              videoModeProvider.overrideWith((_) => fakeVideoCtrl),
            ],
            child: MaterialApp(
              theme: SkiftTheme.dark(),
              home: Scaffold(
                body: Center(
                  child: NowPlayingVideoStage(
                    track: track,
                    maxWidth: 360,
                    maxHeight: 240,
                    accent: SkiftPalette.coralRed,
                    isDark: true,
                    isPlaying: false,
                    isAudioBuffering: false,
                    duration: const Duration(seconds: 230),
                    positionListenable: pos,
                    onTogglePlayPause: () {},
                    onSkipNext: () {},
                    onSkipPrevious: () {},
                    onSeek: (_) async {},
                  ),
                ),
              ),
            ),
          ),
        );
        await tester.pumpAndSettle();

        await tester.tap(find.byKey(const Key('video_stage_quality_button')));
        await tester.pumpAndSettle();

        expect(find.byKey(const Key('video_quality_modal')), findsOneWidget);
        expect(find.text('Video Quality'), findsOneWidget);
        expect(
          find.byKey(const Key('video_quality_modal_done_button')),
          findsOneWidget,
        );
        expect(find.text('Done'), findsOneWidget);
        expect(
          find.descendant(
            of: find.byKey(const Key('video_quality_modal')),
            matching: find.byType(BackdropFilter),
          ),
          findsOneWidget,
        );

        // Selecting 1080p updates preference and closes modal cleanly
        await tester.tap(find.byKey(const Key('video_quality_option_p1080')));
        await tester.pumpAndSettle();
        expect(find.byKey(const Key('video_quality_modal')), findsNothing);
        expect(fakeVideoCtrl.lastRequestedQuality, VideoQualityPreference.p1080);
        expect(tester.takeException(), isNull);
      },
    );
  });
}

class _FakeVideoController extends SkiftVideoController {
  _FakeVideoController({
    required super.ytMusicClient,
    required super.readCurrentTrack,
    required super.readAudioIsPlaying,
    required super.readAudioPosition,
    required super.readPlaybackSpeed,
    required super.readVideoModeEnabled,
    required super.readOfflineMode,
    required super.readCellularDataSaver,
    required super.switchCounterpartAudio,
  });

  VideoQualityPreference? lastRequestedQuality;

  void setTestState(VideoPlaybackState next) {
    state = next;
  }

  @override
  Future<void> setQualityPreference(VideoQualityPreference pref) async {
    lastRequestedQuality = pref;
    state = state.copyWith(qualityPreference: pref);
  }
}

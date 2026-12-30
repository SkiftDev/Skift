import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:google_fonts/google_fonts.dart';
import 'package:skift_app/core/audio/playback_session.dart';
import 'package:skift_app/core/auth/skift_auth_service.dart';
import 'package:skift_app/core/models/home_feed.dart';
import 'package:skift_app/core/models/media_track.dart';
import 'package:skift_app/core/network/direct_ytmusic_client.dart';
import 'package:skift_app/core/providers/skift_providers.dart';
import 'package:skift_app/core/stats/listening_stats_service.dart';
import 'package:skift_app/core/taste/discovery.dart';
import 'package:skift_app/core/taste/smart_playlists.dart';
import 'package:skift_app/core/taste/user_taste_profiler.dart';
import 'package:skift_app/core/theme/skift_theme.dart';
import 'package:skift_app/features/discovery/discovery_sheet.dart';
import 'package:skift_app/features/discovery/smart_playlists_page.dart';
import 'package:material_ui/material_ui.dart';
import 'package:shared_preferences/shared_preferences.dart';

const song = MediaTrack(
  id: 'one',
  title: 'Only One',
  artist: 'Iris',
  provider: TrackProvider.ytmusic,
  videoId: 'aaaaaaaaaaa',
  durationSec: 100,
);
const other = MediaTrack(
  id: 'two',
  title: 'Another',
  artist: 'Linden',
  provider: TrackProvider.soundcloud,
  scId: 44,
);
const local = MediaTrack(
  id: 'one',
  title: 'Only One',
  artist: 'Iris',
  provider: TrackProvider.local,
  localFilePath: 'track.flac',
  isLosslessAvailable: true,
);
const album = MediaTrack(
  id: 'three',
  title: 'Hidden Cut',
  artist: 'Iris',
  provider: TrackProvider.local,
  localFilePath: 'deep.mp3',
);
const profile = UserTasteProfile(artists: ['Iris']);
final now = DateTime(2026, 7, 10, 12);
int days(int age) => now.subtract(Duration(days: age)).millisecondsSinceEpoch;
ListeningHistoryEntry entry(MediaTrack t, int age) => ListeningHistoryEntry(
      trackId: t.id,
      title: t.title,
      artist: t.artist,
      provider: t.provider,
      videoId: t.videoId,
      scId: t.scId,
      playedAtMs: days(age),
    );
ListeningPlayEvent event(int day, int seconds) => ListeningPlayEvent(
      trackId: 'one',
      title: song.title,
      artist: song.artist,
      provider: song.provider,
      playedAtMs: DateTime(2026, 7, day, 23).millisecondsSinceEpoch,
      listenedSec: seconds,
      durationSec: 100,
    );
SmartPlaylists buildLists({
  bool offline = false,
  Discovery settings = const Discovery(),
}) =>
    SmartPlaylists(
      now: now,
      local: const [local, album],
      downloadedAt: {'one': days(2)},
      likes: [entry(song, 90), entry(other, 70)],
      history: [entry(song, 1)],
      stats: ListeningStatsState(
        events: [event(8, 90), event(9, 100), event(1, 100)],
      ),
      profile: profile,
      settings: settings,
      offline: offline,
    );
List<String> ids(SmartPlaylists data, SmartRule rule) =>
    data.resolve(SmartList('', '', rule)).map((t) => t.id).toList();

class _Suggestions extends DirectYtMusicClient {
  @override
  Future<List<MediaTrack>> fetchRadioTracks(
    String videoId, {
    int limit = 25,
    bool forceRefresh = false,
  }) async =>
      [
        for (var i = 0; i < 5; i++)
          MediaTrack(
            id: 'auto$i',
            provider: TrackProvider.ytmusic,
            videoId: 'bbbbbbbbbb$i',
            title: 'Suggestion $i',
            artist: i.isEven ? 'Maple' : 'Cedar',
          ),
      ];
}

Future<SessionStore> seedQueue() async {
  final store = SessionStore(await SharedPreferences.getInstance(), '');
  await store.write(
    'auto',
    const PlaybackSession(
      queue: [song],
      original: [song],
      position: Duration(seconds: 17),
      index: 0,
      repeat: PlaybackRepeatMode.off,
      shuffled: false,
      sound: {},
    ),
    full: true,
  );
  return store;
}

ProviderContainer makeContainer() {
  final c = ProviderContainer(
    overrides: [
      directYtMusicClientProvider.overrideWithValue(_Suggestions()),
      authProvider.overrideWith(
        (ref) =>
            AuthController(ref.read(authServiceProvider), autoHydrate: false),
      ),
    ],
  );
  addTearDown(c.dispose);
  return c;
}

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  setUpAll(() => GoogleFonts.config.allowRuntimeFetching = false);
  setUp(() => SharedPreferences.setMockInitialValues({}));

  test('dynamic lists use dated events, file availability and likes', () {
    final data = buildLists();
    expect(ids(data, SmartRule.repeat), ['one']);
    expect(ids(data, SmartRule.forgotten), ['two']);
    expect(ids(data, SmartRule.night), ['one']);
    expect(ids(data, SmartRule.fresh), ['one']);
    expect(ids(data, SmartRule.lossless), ['one']);
    expect(ids(data, SmartRule.offline), ['one']);
    expect(ids(data, SmartRule.deep), ['three']);
    expect(ids(buildLists(offline: true), SmartRule.forgotten), isEmpty);
    expect(
      data.resolve(const SmartList('', '', SmartRule.repeat)).single.isLocal,
      isTrue,
    );
    expect(
      data.resolve(const SmartList('', '', SmartRule.night, artist: 'iris')),
      hasLength(1),
    );
    expect(
      data.resolve(const SmartList('', '', SmartRule.night, artist: 'Else')),
      isEmpty,
    );
    expect(
      ids(
        buildLists(settings: const Discovery(hidden: {'iris': 'Iris'})),
        SmartRule.repeat,
      ),
      isEmpty,
    );
  });

  test('short skips and old completions do not count as repeats', () {
    final data = SmartPlaylists(
      now: now,
      local: const [local],
      downloadedAt: const {},
      likes: const [],
      history: const [],
      stats: ListeningStatsState(
        events: [event(8, 89), event(9, 100), event(1, 100)],
      ),
      profile: profile,
      settings: const Discovery(),
      offline: false,
    );
    expect(ids(data, SmartRule.repeat), isEmpty);
  });

  test(
      'ranking respects votes, collaborators, discovery slider and neutral order',
      () {
    const tracks = [other, song];
    DiscoveryRanker ranker(Discovery prefs) => DiscoveryRanker(prefs, profile);
    expect(ranker(const Discovery()).rank(tracks), same(tracks));
    expect(ranker(const Discovery(balance: 0)).rank(tracks).first, song);
    expect(
      ranker(const Discovery(balance: 100)).rank([song, other]).first,
      other,
    );
    final more = ranker(
      const Discovery(
        feedback: {
          'one': TrackFeedback('Iris', 'Only One', FeedbackChoice.more),
        },
      ),
    );
    expect(more.rank([other, album]).first, album);
    final less = ranker(
      const Discovery(
        feedback: {
          'one': TrackFeedback('Iris', 'Only One', FeedbackChoice.less),
        },
      ),
    );
    expect(less.rank([album, other]).last, album);
    final hidden = ranker(const Discovery(hidden: {'iris': 'Iris'}));
    expect(
      hidden.rank([song, other, song.copyWith(artist: 'Iris feat. Violet')]),
      [other],
    );
    const data = PulseFeedData(
      ytmShelves: [MusicShelf(title: 'Songs', subtitle: '', tracks: tracks)],
      soundCloudTrending: tracks,
      serverVaultTracks: tracks,
      isFromLiveServer: true,
    );
    final filtered = hidden.feed(data);
    expect(filtered.ytmShelves.single.tracks, [other]);
    expect(filtered.soundCloudTrending, [other]);
    expect(filtered.serverVaultTracks, tracks);
  });

  test('feedback and custom rules persist per user while private mode expires',
      () async {
    final first = DiscoveryController('alice');
    addTearDown(first.dispose);
    await first.rate(song, FeedbackChoice.exclude);
    await first.setBalance(80);
    await first.toggleArtist('Linden');
    first.privateMode(true);
    await first.saveList(
      const SmartList(
        'a',
        'My latest',
        SmartRule.fresh,
        artist: 'Iris',
        offlineOnly: true,
      ),
    );
    final restored = DiscoveryController('alice');
    final otherUser = DiscoveryController('bob');
    addTearDown(restored.dispose);
    addTearDown(otherUser.dispose);
    await restored.ready;
    await otherUser.ready;
    expect(restored.state.private, isFalse);
    expect(restored.state.balance, 80);
    expect(restored.state.learns(song.id, song.artist), isFalse);
    expect(restored.state.hides('LINDEN'), isTrue);
    expect(restored.state.lists.single.offlineOnly, isTrue);
    expect(otherUser.state.lists, isEmpty);
    await restored.rate(song, FeedbackChoice.exclude);
    expect(restored.state.learns('one', 'Iris'), isTrue);
    await restored.deleteList('a');
    expect(restored.state.lists, isEmpty);
    final prefs = await SharedPreferences.getInstance();
    await DiscoveryController.clearAll(prefs);
    await first.setBalance(10);
    expect(
      prefs.getKeys().where((k) => k.startsWith(DiscoveryController.prefix)),
      isEmpty,
    );
  });

  test('excluded songs leave the profile without removing likes and history',
      () async {
    final c = makeContainer();
    final controls = c.read(discoveryProvider.notifier);
    await controls.ready;
    final taste = c.read(listeningTasteProvider.notifier);
    await taste.reloadFromStorage();
    await taste.toggleLikedTrack(song, true);
    await taste.recordPlay(song);
    expect(c.read(listeningTasteProvider).profile.artists, contains('Iris'));
    await controls.rate(song, FeedbackChoice.exclude);
    final updated = c.read(listeningTasteProvider);
    expect(updated.profile.artists, isNot(contains('Iris')));
    expect(updated.history, hasLength(1));
    expect(updated.likedTracks, hasLength(1));
  });

  test('feedback filters autoplay and preserves manual choices', () async {
    await seedQueue();
    final c = makeContainer();
    final audio = c.read(audioControllerProvider.notifier);
    final controls = c.read(discoveryProvider.notifier);
    await controls.ready;
    await audio.sessions.ready;
    final suggestions = await audio.loadRelatedForTrack(song);
    expect(suggestions, hasLength(5));
    expect(c.read(audioControllerProvider).queue, hasLength(6));
    audio.playNext(suggestions[2]);
    await controls.toggleArtist('Maple');
    await Future<void>.delayed(Duration.zero);
    final next = c.read(audioControllerProvider);
    expect(next.queue.map((t) => t.id), ['one', 'auto2', 'auto1', 'auto3']);
    expect(next.relatedTracks.map((t) => t.id), ['auto1', 'auto3']);
    await controls.toggleArtist('Maple');
    await Future<void>.delayed(Duration.zero);
    expect(c.read(audioControllerProvider).relatedTracks, hasLength(5));
  });

  test('private playback skips history, statistics and saved queue', () async {
    final store = await seedQueue();
    final c = makeContainer();
    final audio = c.read(audioControllerProvider.notifier);
    final controls = c.read(discoveryProvider.notifier);
    await controls.ready;
    await audio.sessions.ready;
    expect(audio.sessions.canSave, isTrue);
    controls.privateMode(true);
    await audio.seek(const Duration(seconds: 42));
    audio.onTrackStarted!(song, null);
    audio.onListeningSecondsElapsed!(song, 28, forcePersist: true);
    expect(audio.sessions.canSave, isFalse);
    controls.privateMode(false);
    audio.onTrackPlaybackEnded!(song, 90, 100);
    expect(c.read(listeningTasteProvider).history, isEmpty);
    expect(c.read(listeningStatsProvider).events, isEmpty);
    await audio.sessions.flush();
    expect(store.read('auto')?.position.inSeconds, 17);
  });

  testWidgets('song menu explains ranking, records feedback and reverses hides',
      (tester) async {
    final c = makeContainer();
    await c.read(discoveryProvider.notifier).ready;
    await tester.pumpWidget(
      UncontrolledProviderScope(
        container: c,
        child: MaterialApp(
          theme: SkiftTheme.dark(),
          home: const Scaffold(body: DiscoverySheet(track: song)),
        ),
      ),
    );
    await tester.pump();
    await tester.tap(find.text('Why am I hearing this?'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('More like this'));
    await tester.pumpAndSettle();
    expect(
      c.read(discoveryProvider).feedback['one']?.choice,
      FeedbackChoice.more,
    );
    await tester.ensureVisible(find.text('Hide this artist'));
    await tester.tap(find.text('Hide this artist'));
    await tester.pumpAndSettle();
    expect(c.read(discoveryProvider).hides('Iris'), isTrue);
    await tester.tap(find.text('Unhide artist'));
    await tester.pumpAndSettle();
    expect(c.read(discoveryProvider).hides('Iris'), isFalse);
  });

  testWidgets('create and open a named dynamic playlist', (tester) async {
    final c = makeContainer();
    await c.read(discoveryProvider.notifier).ready;
    await tester.pumpWidget(
      UncontrolledProviderScope(
        container: c,
        child: MaterialApp(
          theme: SkiftTheme.dark(),
          home: const SmartPlaylistsPage(),
        ),
      ),
    );
    await tester.pumpAndSettle();
    await tester.tap(find.byKey(const Key('smart_create')));
    await tester.pumpAndSettle();
    await tester.enterText(find.byKey(const Key('smart_name')), 'My finds');
    await tester.ensureVisible(find.byKey(const Key('smart_save')));
    await tester.tap(find.byKey(const Key('smart_save')));
    await tester.pumpAndSettle();
    await tester.tap(find.text('My finds'));
    await tester.pumpAndSettle();
    expect(find.byTooltip('Edit rules'), findsOneWidget);
    expect(find.textContaining('No matches yet'), findsOneWidget);
    await tester.pumpWidget(const SizedBox.shrink());
    await tester.pump();
  });
}

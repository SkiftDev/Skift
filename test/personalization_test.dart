import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:google_fonts/google_fonts.dart';
import 'package:skift_app/core/audio/skift_audio_controller.dart';
import 'package:skift_app/core/auth/skift_auth_service.dart';
import 'package:skift_app/core/config/app_config.dart';
import 'package:skift_app/core/models/audio_fx_state.dart';
import 'package:skift_app/core/models/lyric_cues.dart';
import 'package:skift_app/core/models/lyrics_document.dart';
import 'package:skift_app/core/models/media_track.dart';
import 'package:skift_app/core/network/direct_soundcloud_client.dart';
import 'package:skift_app/core/network/direct_ytmusic_client.dart';
import 'package:skift_app/core/providers/skift_providers.dart';
import 'package:skift_app/core/stats/listening_journal.dart';
import 'package:skift_app/core/stats/listening_stats_service.dart';
import 'package:skift_app/core/taste/discovery.dart';
import 'package:skift_app/core/taste/user_taste_profiler.dart';
import 'package:skift_app/core/theme/skift_theme.dart';
import 'package:skift_app/features/player/widgets/lyric_tools_page.dart';
import 'package:skift_app/features/stats/listening_journal_page.dart';
import 'package:material_ui/material_ui.dart';
import 'package:shared_preferences/shared_preferences.dart';

const track = MediaTrack(
  id: 'a',
  title: 'Example',
  artist: 'Artist A',
  provider: TrackProvider.local,
  localFilePath: 'a.mp3',
  durationSec: 120,
);
const second = MediaTrack(
  id: 'b',
  title: 'Other',
  artist: 'Artist B',
  provider: TrackProvider.local,
);
final now = DateTime(2026, 7, 7, 20);
ListeningPlayEvent event(int hours, {int seconds = 100}) => ListeningPlayEvent(
      trackId: track.id,
      title: track.title,
      artist: track.artist,
      provider: track.provider,
      playedAtMs: now.subtract(Duration(hours: hours)).millisecondsSinceEpoch,
      listenedSec: seconds,
      durationSec: 120,
    );

const doc = LyricsDocument(
  found: true,
  source: 'fixture',
  offsetMs: 200,
  plainLyrics: '',
  syncedLines: [
    LyricLine(
      timestamp: Duration(seconds: 1),
      text: 'Example one',
      translation: 'Translation',
      romanized: 'Reading',
    ),
    LyricLine(timestamp: Duration(seconds: 4), text: 'Example two'),
    LyricLine(
      timestamp: Duration(seconds: 7),
      text: 'Final cue',
      endTime: Duration(seconds: 9),
    ),
  ],
);

class _Player extends SkiftAudioController {
  _Player()
      : super(
          readConfig: SkiftAppConfig.initial,
          readFx: AudioFxState.new,
          ytMusicClient: DirectYtMusicClient(),
          soundCloudClient: DirectSoundCloudClient(),
          autoHydrateLastPlayed: false,
        ) {
    state = const PlaybackState(
      currentTrack: track,
      duration: Duration(seconds: 120),
    );
  }
  final jumps = <int>[];
  void move(int ms) => state =
      state.copyWith(isPlaying: true, position: Duration(milliseconds: ms));
  void changeSong() => state = state.copyWith(currentTrack: second);
  @override
  Future<void> seek(Duration target) async {
    jumps.add(target.inMilliseconds);
    move(target.inMilliseconds);
  }
}

ProviderContainer container() {
  final c = ProviderContainer(
    overrides: [
      authProvider.overrideWith(
        (ref) =>
            AuthController(ref.read(authServiceProvider), autoHydrate: false),
      ),
      audioControllerProvider.overrideWith((_) => _Player()),
    ],
  );
  addTearDown(c.dispose);
  return c;
}

Future<void> open(
  WidgetTester tester,
  ProviderContainer c,
  Widget child,
) async {
  tester.view.physicalSize = const Size(360, 760);
  tester.view.devicePixelRatio = 1;
  addTearDown(tester.view.reset);
  await c.read(personalLibraryProvider.notifier).ready;
  await tester.pumpWidget(
    UncontrolledProviderScope(
      container: c,
      child: MaterialApp(theme: SkiftTheme.dark(), home: child),
    ),
  );
  await tester.pumpAndSettle();
}

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  setUpAll(() => GoogleFonts.config.allowRuntimeFetching = false);
  setUp(() => SharedPreferences.setMockInitialValues({}));

  test(
      'separate plays, retained notes, cleared journal, isolated owners and removed bookmarks',
      () async {
    final store = PersonalLibraryController('a');
    addTearDown(store.dispose);
    await store
        .save(JournalEntry(event(26), note: 'On the train', mood: 'Calm'));
    await store.toggleMark(track.id, 's.0.1000.0');
    final other = PersonalLibraryController('a.play');
    addTearDown(other.dispose);
    await other.ready;
    expect(other.state.entries, isEmpty);
    expect(other.state.marks, isEmpty);
    final restored = PersonalLibraryController('a');
    addTearDown(restored.dispose);
    await restored.ready;
    final plays = [event(26, seconds: 115), event(1)];
    final timeline = restored.state.timeline(plays);
    expect(timeline, hasLength(2));
    expect(timeline.first.saved, isFalse);
    expect(timeline.last.play.listenedSec, 115);
    expect(
      restored.state.timeline([], query: 'TRAIN', mood: 'Calm').single.note,
      'On the train',
    );
    expect(
      restored.state.timeline(plays, savedOnly: true, query: '2026-07-06'),
      hasLength(1),
    );
    await restored.clearJournal();
    expect(restored.state.entries, isEmpty);
    expect(restored.state.marks[track.id], {'s.0.1000.0'});
    final prefs = await SharedPreferences.getInstance();
    await PersonalLibraryController.clearAll(prefs);
    await restored.save(JournalEntry(event(2), note: 'stale'));
    expect(
      prefs
          .getKeys()
          .where((k) => k.startsWith(PersonalLibraryController.prefix)),
      isEmpty,
    );
  });

  test(
      'search indexes translations, readings, plain lyrics and honors cut and offset',
      () {
    final cues = LyricCue.prepare(doc);
    expect(cues.first.matches('TRANSLATION'), isTrue);
    expect(cues.first.matches('reading'), isTrue);
    expect(cues.first.startMs, 1200);
    final adjusted = LyricCue.prepare(doc, offsetMs: -1200, durationMs: 7200);
    expect(adjusted.first.id, cues.first.id);
    expect(adjusted.first.startMs, 0);
    expect(adjusted.last.endMs, 7200);
    final range = PracticeRange.select(adjusted, 1, 0)!;
    expect(range.start, Duration.zero);
    expect(range.end.inMilliseconds, 5800);
    final plain = LyricCue.prepare(
      const LyricsDocument(
        found: true,
        source: 'test',
        syncedLines: [],
        plainLyrics: 'Plain\n\nMore',
      ),
    );
    expect(plain, hasLength(2));
    expect(plain.last.matches('more'), isTrue);
    expect(PracticeRange.select(plain, 0, 1), isNull);
    final alt = LyricCue.prepare(
      doc.copyWith(
        alternates: [
          const LyricsAlternate(
            provider: 'alt',
            durationSec: 3,
            syncedLines: [
              LyricLine(timestamp: Duration(seconds: 1), text: 'Alternate'),
            ],
          ),
        ],
      ),
      variant: 1,
    );
    expect(alt.single.id, isNot(cues.first.id));
    expect(PracticeRange.select(alt, 0, 0), isNull);
  });

  test('time of day, repeated plays and early skips adjust automatic ranking',
      () {
    DiscoveryRanker rank(
      List<ListeningPlayEvent> plays, {
      Discovery prefs = const Discovery(),
      List<ListeningHistoryEntry> history = const [],
    }) =>
        DiscoveryRanker(
          prefs,
          const UserTasteProfile(),
          now: now,
          events: plays,
          history: history,
        );
    final favorite = rank([event(24), event(48)]);
    expect(favorite.rank([second, track]).first, track);
    expect(favorite.explain(track).reasons.join(), contains('time of day'));
    expect(rank([event(1), event(2)]).rank([track, second]).first, second);
    final skipped = ListeningHistoryEntry.fromTrack(track)
        .copyWith(skipCount: 2, playedAtMs: now.millisecondsSinceEpoch);
    expect(rank([], history: [skipped]).rank([track, second]).first, second);
    expect(rank([event(24 * 31), event(1, seconds: 3)]).active, isFalse);
    for (final settings in [
      const Discovery(private: true),
      const Discovery(adaptive: false),
    ]) {
      expect(
        rank([event(1), event(2)], prefs: settings, history: [skipped]).active,
        isFalse,
      );
    }
    final excluded = rank(
      [event(24), event(48)],
      prefs: const Discovery(
        feedback: {
          'a': TrackFeedback('Artist A', 'Example', FeedbackChoice.exclude),
        },
      ),
    );
    expect(excluded.explain(second.copyWith(artist: track.artist)).score, 0);
    final explicit = rank(
      [event(1), event(2)],
      prefs: const Discovery(
        feedback: {
          'a': TrackFeedback('Artist A', 'Example', FeedbackChoice.more),
        },
      ),
    );
    expect(explicit.explain(track).score, greaterThan(20));
    expect(explicit.explain(track).reasons.join(), isNot(contains('variety')));
    expect(
      Discovery.decode(const Discovery(adaptive: false).encode()).adaptive,
      isFalse,
    );
  });

  test('provider adapts between plays and honors the discovery controls',
      () async {
    final c = container();
    final controls = c.read(discoveryProvider.notifier);
    await controls.ready;
    final stats = c.read(listeningStatsProvider.notifier);
    await stats.hydrate();
    final clock = DateTime.now();
    await stats.recordPlayStart(
      track,
      now: clock.subtract(const Duration(days: 1)),
    );
    await stats.recordListeningSeconds(track, 100);
    await stats.recordPlayStart(second, now: clock);
    final ranked = c.read(discoveryRankerProvider);
    expect(ranked.rank([second, track]).first, track);
    await stats.recordListeningSeconds(second, 5);
    expect(c.read(discoveryRankerProvider), same(ranked));
    controls.privateMode(true);
    expect(c.read(discoveryRankerProvider).active, isFalse);
    controls.privateMode(false);
    expect(c.read(discoveryRankerProvider).active, isTrue);
    await controls.setAdaptive(false);
    expect(c.read(discoveryRankerProvider).active, isFalse);
  });

  testWidgets('journal saves and removes a mood and note on one play',
      (tester) async {
    final c = container();
    final stats = c.read(listeningStatsProvider.notifier);
    await stats.hydrate();
    await stats.recordPlayStart(track, now: now);
    await open(tester, c, const ListeningJournalPage());
    await tester.tap(find.text('Add a mood or note'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Calm').last);
    await tester.enterText(find.byType(TextField).last, 'Train ride');
    await tester.tap(find.text('Save entry'));
    await tester.pumpAndSettle();
    expect(find.textContaining('Train ride'), findsOneWidget);
    expect(c.read(personalLibraryProvider).entries.values.single.mood, 'Calm');
    await tester.tap(find.textContaining('Train ride'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Remove note and mood'));
    await tester.pumpAndSettle();
    expect(c.read(personalLibraryProvider).entries, isEmpty);
    expect(find.text(track.title), findsOneWidget);
  });

  testWidgets('bookmarks, jump, loop and release when the song changes',
      (tester) async {
    final c = container();
    await open(tester, c, const LyricToolsPage(track: track, document: doc));
    final player = c.read(audioControllerProvider.notifier) as _Player;
    await tester.enterText(find.byType(TextField), 'Translation');
    await tester.pumpAndSettle();
    expect(find.text('Example two'), findsNothing);
    await tester.tap(find.byTooltip('Bookmark line'));
    await tester.pumpAndSettle();
    await tester.tap(find.byTooltip('Clear search'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Bookmarks'));
    await tester.pumpAndSettle();
    expect(find.byTooltip('Remove bookmark'), findsOneWidget);
    expect(find.text('Example two'), findsNothing);
    await tester.tap(find.text('Bookmarks'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Example two'));
    await tester.pumpAndSettle();
    expect(player.jumps.single, 4200);
    await tester.tap(find.byTooltip('Start loop here').first);
    await tester.pumpAndSettle();
    await tester.tap(find.text('Example two'));
    await tester.pumpAndSettle();
    expect(player.jumps, [4200, 1200]);
    player.move(7300);
    await tester.pumpAndSettle();
    expect(player.jumps, [4200, 1200, 1200]);
    player.changeSong();
    await tester.pumpAndSettle();
    player.move(7500);
    await tester.pumpAndSettle();
    expect(player.jumps, hasLength(3));
    expect(find.textContaining('song changed'), findsOneWidget);
  });
}

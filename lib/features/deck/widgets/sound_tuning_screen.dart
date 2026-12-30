import 'dart:async';
import 'dart:math';

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';

import '../../../core/models/music_style.dart';
import '../../../core/audio/audio_output_service.dart';
import '../../../core/audio/sound_lab_presets.dart';
import '../../../core/audio/sound_lab_telemetry.dart';
import '../../../core/audio/sound_tuning.dart';
import '../../../core/models/audio_fx_state.dart';
import '../../../core/providers/skift_providers.dart';
import '../../../core/theme/skift_theme.dart';
import 'tuning_response.dart';

class SoundTuningScreen extends StatelessWidget {
  const SoundTuningScreen({super.key});

  static Future<void> show(BuildContext context) =>
      Navigator.of(context).push<void>(
        MaterialPageRoute(builder: (_) => const SoundTuningScreen()),
      );

  @override
  Widget build(BuildContext context) =>
      const SoundLabSession(enabled: true, child: _Assistant());
}

class _Assistant extends ConsumerStatefulWidget {
  const _Assistant();
  @override
  ConsumerState<_Assistant> createState() => _AssistantState();
}

class _AssistantState extends ConsumerState<_Assistant>
    with WidgetsBindingObserver {
  late final AudioFxNotifier studio;
  final name = TextEditingController();
  final random = Random();
  final samples = List<double>.filled(48, 0);
  SoundLabTelemetry? telemetry;
  TuningGoal goal = TuningGoal.bass;
  TuningReference? reference;
  ListeningPair? pair;
  TuningCurve? result;
  bool detailed = false;
  bool blind = true;
  bool assign = true;
  bool ready = false;
  bool saving = false;
  int round = 0;
  int? side;
  int heard = 0;
  int request = 0;
  int sampleFrames = 0;
  int monitorEpoch = 0;
  double strength = 1;
  double? dragging;
  String? error;
  Timer? audition;
  Timer? changeSide;
  AudioOutputDevice? output;
  final scroll = ScrollController();

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
    studio = ref.read(audioFxProvider.notifier);
    studio.presetsReady.then((_) {
      if (mounted) setState(() => ready = true);
    });
  }

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    final next = SoundLabSession.of(context);
    if (identical(telemetry, next)) return;
    telemetry?.spectrum.removeListener(collect);
    telemetry = next;
    next.spectrum.addListener(collect);
  }

  void collect() {
    final spectrum = telemetry?.spectrum.value;
    if (reference != null ||
        spectrum == null ||
        spectrum.length != samples.length) {
      return;
    }
    if (!spectrum.any((x) => x.isFinite && x > .01)) return;
    if (sampleFrames == 0) {
      for (int i = 0; i < samples.length; i++) {
        samples[i] = spectrum[i].isFinite ? spectrum[i] : 0.0;
      }
    } else {
      for (int i = 0; i < samples.length; i++) {
        final v = spectrum[i].isFinite ? spectrum[i] : 0.0;
        samples[i] = samples[i] * .85 + v * .15;
      }
    }
    sampleFrames++;
  }

  TuningDspContext _dspContext() {
    final t = telemetry;
    return TuningDspContext(
      dvcActive: t?.dvcActive,
      masterVolumeDb: t?.masterDb ?? 0.0,
      volumeBoost: t?.volumeBoost ?? 1.0,
    );
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    if (state != AppLifecycleState.resumed && mounted && !saving) {
      setState(stop);
    }
  }

  void stop() {
    request++;
    audition?.cancel();
    changeSide?.cancel();
    side = null;
    studio.cancelTuning();
  }

  @override
  void dispose() {
    WidgetsBinding.instance.removeObserver(this);
    telemetry?.spectrum.removeListener(collect);
    stop();
    scroll.dispose();
    name.dispose();
    super.dispose();
  }

  void reset([String? message]) {
    if (saving) return;
    setState(() {
      stop();
      pair = null;
      reference = null;
      dragging = null;
      result = null;
      heard = 0;
      sampleFrames = 0;
      monitorEpoch++;
      samples.fillRange(0, samples.length, 0);
      error = message;
    });
    top();
  }

  Future<void> resetSettings() async {
    final fx = ref.read(audioFxProvider);
    final device = ref.read(audioOutputProvider).activeDevice;
    final key = AudioFxNotifier.deviceKeyForOutput(device);
    final preset = fx.activeSavedPreset;
    final assigned = preset != null &&
        fx.deviceAssignments[key]?.presetName == preset.name;
    final confirmed = await showDialog<bool>(
      context: context,
      builder: (context) => AlertDialog(
        title: const Text('Reset personalization?'),
        content: Text(
          [
            if (preset?.beforeTuning != null)
              'Restore the EQ and stereo width from before this preset.'
            else
              'No earlier EQ was recorded. This will flatten the current EQ, restore normal stereo width and enable automatic preamp and limiting.',
            if (assigned)
              'This will undo the preset assignment for ${device.name}.',
            'Saved presets will be kept.',
          ].join(' '),
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(context, false),
            child: const Text('Cancel'),
          ),
          FilledButton(
            onPressed: () => Navigator.pop(context, true),
            child: const Text('Reset'),
          ),
        ],
      ),
    );
    if (!mounted || confirmed != true) return;
    if (ref.read(audioFxProvider) != fx ||
        ref.read(audioOutputProvider).activeDevice != device) {
      reset('Your sound settings changed. Please try again.');
      return;
    }
    setState(() => saving = true);
    try {
      await studio.resetTuning();
      if (!mounted) return;
      saving = false;
      detailed = false;
      blind = true;
      goal = TuningGoal.bass;
      strength = 1;
      reset();
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text('Personalization reset')),
      );
    } catch (_) {
      if (mounted) {
        setState(() {
          saving = false;
          error = 'Could not reset personalization. Please try again.';
        });
      }
    }
  }

  void top() {
    if (scroll.hasClients) scroll.jumpTo(0);
  }

  void begin({bool skip = false}) {
    final fx = ref.read(audioFxProvider);
    final route = ref.read(audioOutputProvider);
    output = route.activeDevice;
    assign = route.isSupported &&
        !fx.deviceAssignments
            .containsKey(AudioFxNotifier.deviceKeyForOutput(output!));
    reference = TuningReference(fx, spectrum: samples, dsp: _dspContext());
    monitorEpoch++;
    var label = goal.label;
    var n = 2;
    while (fx.savedPresets
        .any((p) => p.name.toLowerCase() == label.toLowerCase())) {
      label = '${goal.label} ${n++}';
    }
    name.text = label;
    error = null;
    if (skip) {
      review(1);
    } else {
      compare(1, 0, 1);
    }
  }

  void compare(int step, double a, double b) {
    stop();
    round = step;
    heard = 0;
    final next =
        reference!.compare(goal, a, b, flip: blind && random.nextBool());
    if (!next.matched) {
      reset(
        'These settings leave too little headroom for a fair comparison. Reduce your EQ boosts and try again.',
      );
      return;
    }
    setState(() => pair = next);
    top();
    unawaited(listen(0, sequence: true));
  }

  Future<void> listen(int index, {bool sequence = false}) async {
    if (saving) return;
    final id = ++request;
    audition?.cancel();
    changeSide?.cancel();
    final playing = ref.read(audioControllerProvider);
    if (!playing.isPlaying ||
        playing.isBuffering ||
        playing.currentTrack?.isLive != false) {
      return;
    }
    final option = pair!.options[index];
    if (!pair!.matched) return;
    setState(() {
      side = index;
      monitorEpoch++;
      error = null;
    });
    final ok = await studio.previewTuning(option.fx);
    if (!mounted || request != id) return;
    if (!ok) {
      stop();
      setState(
        () => error =
            'Live preview is unavailable. Check Sound Lab and try again.',
      );
      return;
    }
    audition = Timer(const Duration(milliseconds: 1200), () {
      if (!mounted || id != request) return;
      final playback = ref.read(audioControllerProvider);
      if (playback.isPlaying && !playback.isBuffering) {
        setState(() => heard |= 1 << index);
      }
    });
    if (sequence) {
      changeSide = Timer(const Duration(seconds: 6), () {
        if (mounted && id == request) unawaited(listen(1));
      });
    }
  }

  void prefer() {
    final chosen = pair!.strengths[side!];
    if (round == 1) {
      compare(2, chosen, chosen == 0 ? .5 : 1.5);
    } else {
      review(chosen);
    }
  }

  void review(double amount, {bool scrollToTop = true}) {
    stop();
    final refCurve = reference!;
    dragging = null;
    strength = amount;
    result = amount == 0
        ? refCurve.before
        : refCurve.compensate(goal.tune(refCurve.before.fx, amount));
    pair = refCurve.compare(goal, 0, amount, flip: false);
    setState(() {
      monitorEpoch++;
      error = null;
    });
    if (scrollToTop) top();
  }

  Future<void> save() async {
    if (saving || result == null || result!.risk) return;
    setState(() {
      saving = true;
      error = null;
    });
    try {
      await studio.saveTuning(
        result!.fx,
        name.text,
        device: assign ? output : null,
        dsp: reference?.dsp ?? _dspContext(),
      );
      if (!mounted) return;
      final title = name.text.trim();
      final messenger = ScaffoldMessenger.of(context);
      setState(() => saving = false);
      Navigator.pop(context);
      messenger.showSnackBar(
        SnackBar(
          content: Text(
            assign ? 'Saved $title for ${output!.name}' : 'Saved $title',
          ),
        ),
      );
    } on ArgumentError catch (e) {
      error = e.message.toString();
    } on StateError catch (e) {
      error = e.message;
    } catch (_) {
      error = 'Couldn’t save the preset. Please try again.';
    } finally {
      if (mounted && saving) setState(() => saving = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final colors = context.tokens;
    final device = ref.watch(audioOutputProvider.select((s) => s.activeDevice));
    final supported =
        ref.watch(audioOutputProvider.select((s) => s.isSupported));
    final fx = ref.watch(audioFxProvider);
    final playback = ref.watch(
      audioControllerProvider.select(
        (s) => (
          track: s.currentTrack,
          playing: s.isPlaying,
          loading: s.isBuffering
        ),
      ),
    );
    final direct = ref.watch(
      audioEngineProvider.select(
        (s) => s.bitPerfectEnabled && (s.bitPerfectReady || s.isDirectOutput),
      ),
    );
    final track = playback.track;
    final blocked = !SoundLabPresets.native
        ? 'Live comparison needs the Android audio engine.'
        : fx.masterBypass
            ? 'Enable the Sound Lab engine to compare.'
            : direct
                ? 'Leave bit-perfect playback to hear EQ changes.'
                : track == null || track.isLive
                    ? 'Choose a song to compare. Live radio bypasses Sound Lab.'
                    : null;
    final running = blocked == null && playback.playing && !playback.loading;
    ref.listen(
        audioOutputProvider
            .select((s) => AudioFxNotifier.deviceKeyForOutput(s.activeDevice)),
        (prev, next) {
      if (prev != next && reference != null) {
        reset('Output changed. Start a new comparison for this device.');
      }
    });
    ref.listen(audioControllerProvider.select((s) => s.currentTrack?.id),
        (prev, next) {
      if (prev != next) reset('Song changed. Start again to match this track.');
    });
    ref.listen(
        audioControllerProvider.select((s) => s.isPlaying && !s.isBuffering),
        (_, next) {
      if (!next && side != null && !saving) setState(stop);
    });
    ref.listen(authProvider.select((s) => s.user?.id), (_, next) {
      if (mounted) Navigator.of(context).maybePop();
    });
    final setup = reference == null;
    final reviewMode = result != null;
    return PopScope(
      canPop: !saving,
      child: Scaffold(
        backgroundColor: colors.canvas,
        appBar: AppBar(
          title: const Text('Personalize your sound'),
          actions: [
            if (!setup)
              IconButton(
                tooltip: 'Start over',
                onPressed: saving ? null : () => reset(),
                icon: const Icon(Icons.restart_alt_rounded),
              ),
          ],
        ),
        body: SafeArea(
          child: Center(
            child: ConstrainedBox(
              constraints: const BoxConstraints(maxWidth: 610),
              child: SingleChildScrollView(
                controller: scroll,
                padding: const EdgeInsets.fromLTRB(20, 6, 20, 30),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    Row(
                      children: [
                        Icon(
                          Icons.speaker_group_outlined,
                          color: colors.accent,
                        ),
                        const SizedBox(width: 12),
                        Expanded(
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              Text(
                                supported ? device.name : 'Current output',
                                maxLines: 1,
                                overflow: TextOverflow.ellipsis,
                                style: context.text.titleMedium
                                    ?.copyWith(fontWeight: FontWeight.bold),
                              ),
                              Text(
                                track == null
                                    ? 'No song selected'
                                    : '${context.musicTitle(track.title)} · ${context.musicArtist(track.artist)}',
                                maxLines: 2,
                                overflow: TextOverflow.ellipsis,
                                style: context.text.bodySmall
                                    ?.copyWith(color: colors.inkMuted),
                              ),
                            ],
                          ),
                        ),
                        if (blocked == null)
                          IconButton(
                            tooltip:
                                playback.playing ? 'Pause song' : 'Play song',
                            onPressed: playback.loading
                                ? null
                                : () {
                                    final audio = ref
                                        .read(audioControllerProvider.notifier);
                                    if (playback.playing) {
                                      unawaited(audio.pause());
                                    } else {
                                      unawaited(audio.play());
                                    }
                                  },
                            icon: Icon(
                              playback.playing
                                  ? Icons.pause_circle_filled_rounded
                                  : Icons.play_circle_fill_rounded,
                              size: 38,
                              color: colors.accent,
                            ),
                          ),
                      ],
                    ),
                    const SizedBox(height: 16),
                    TuningMonitor(running: running, resetToken: monitorEpoch),
                    const SizedBox(height: 18),
                    if (blocked != null || !running)
                      Padding(
                        padding: const EdgeInsets.only(bottom: 14),
                        child: Text(
                          blocked ??
                              'Play this song to listen to both versions.',
                          style: context.text.bodyMedium
                              ?.copyWith(color: colors.inkMuted),
                        ),
                      ),
                    if (setup)
                      ...setupView(fx, running)
                    else if (reviewMode)
                      ...reviewView(running, fx)
                    else
                      ...listeningView(running),
                    if (setup)
                      TextButton.icon(
                        key: const Key('reset_tuning'),
                        onPressed: ready && !saving ? resetSettings : null,
                        icon: const Icon(Icons.restart_alt_rounded),
                        label: const Text('Reset settings'),
                      ),
                    if (error != null)
                      Padding(
                        padding: const EdgeInsets.symmetric(vertical: 12),
                        child:
                            Text(error!, style: TextStyle(color: colors.coral)),
                      ),
                  ],
                ),
              ),
            ),
          ),
        ),
      ),
    );
  }

  Widget action(String text, VoidCallback? onTap, String id) => FilledButton(
        key: Key(id),
        style: FilledButton.styleFrom(
          minimumSize: const Size(0, 52),
          foregroundColor: context.tokens.onAccent,
          backgroundColor: context.tokens.accent,
        ),
        onPressed: onTap,
        child: Text(text, textAlign: TextAlign.center),
      );

  Widget heading(String text) => Padding(
        padding: const EdgeInsets.only(bottom: 10),
        child: Text(
          text,
          style:
              context.text.headlineSmall?.copyWith(fontWeight: FontWeight.w800),
        ),
      );

  List<Widget> setupView(AudioFxState fx, bool running) {
    final colors = context.tokens;
    final allowed = ready && !saving && goal.unavailable(fx) == null;
    return [
      SegmentedButton<bool>(
        style: SegmentedButton.styleFrom(
          foregroundColor: colors.ink,
          backgroundColor: colors.surface,
          selectedBackgroundColor: colors.accent,
          selectedForegroundColor: colors.accent.computeLuminance() > .179
              ? Colors.black
              : Colors.white,
        ),
        segments: const [
          ButtonSegment(value: false, label: Text('Simple')),
          ButtonSegment(value: true, label: Text('Studio')),
        ],
        selected: {detailed},
        onSelectionChanged: (v) => setState(() => detailed = v.first),
      ),
      const SizedBox(height: 22),
      heading('What would you like to change?'),
      for (final g in TuningGoal.values)
        Padding(
          padding: const EdgeInsets.only(bottom: 8),
          child: Material(
            color: goal == g ? colors.accent.withAlpha(26) : colors.surface,
            clipBehavior: Clip.antiAlias,
            shape: RoundedRectangleBorder(
              borderRadius: BorderRadius.circular(16),
              side: BorderSide(
                color: goal == g ? colors.accent : colors.border,
              ),
            ),
            child: ListTile(
              key: Key('goal_${g.name}'),
              selected: goal == g,
              selectedColor: colors.accent,
              leading: Icon(
                switch (g) {
                  TuningGoal.bass => Icons.speaker_rounded,
                  TuningGoal.vocals => Icons.mic_none_rounded,
                  TuningGoal.space => Icons.surround_sound_rounded,
                  TuningGoal.soft => Icons.waves_rounded,
                  TuningGoal.natural => Icons.spa_outlined,
                },
              ),
              title: Text(g.label),
              subtitle:
                  goal == g ? Text(g.unavailable(fx) ?? g.description) : null,
              trailing:
                  goal == g ? const Icon(Icons.check_circle_rounded) : null,
              onTap: () => setState(() {
                goal = g;
                error = null;
              }),
            ),
          ),
        ),
      SwitchListTile(
        contentPadding: EdgeInsets.zero,
        key: const Key('tuning_blind'),
        title: const Text('Blind comparison'),
        subtitle: const Text(
          'Randomize A and B and hide the settings until you decide.',
        ),
        value: blind,
        onChanged: (v) => setState(() => blind = v),
      ),
      action(
        'Start tuning',
        allowed && running ? () => begin() : null,
        'start_tuning',
      ),
      TextButton(
        key: const Key('preview_curve'),
        onPressed: allowed ? () => begin(skip: true) : null,
        child: const Text('Review without listening'),
      ),
    ];
  }

  Widget sides(bool running, {bool reviewing = false}) => Row(
        children: [
          for (final i in [0, 1]) ...[
            if (i == 1) const SizedBox(width: 12),
            Expanded(
              child: OutlinedButton(
                key: Key('tuning_side_$i'),
                style: OutlinedButton.styleFrom(
                  backgroundColor: side == i
                      ? context.tokens.accent
                      : context.tokens.surface,
                  foregroundColor:
                      side == i ? context.tokens.onAccent : context.tokens.ink,
                  padding:
                      const EdgeInsets.symmetric(vertical: 22, horizontal: 6),
                  shape: RoundedRectangleBorder(
                    borderRadius: BorderRadius.circular(18),
                  ),
                ),
                onPressed: running && !saving && pair!.matched
                    ? () => listen(i)
                    : null,
                child: Column(
                  children: [
                    Icon(
                      side == i
                          ? Icons.graphic_eq_rounded
                          : Icons.headphones_rounded,
                    ),
                    Text(
                      reviewing
                          ? (i == 0 ? 'Before' : 'After')
                          : (i == 0 ? 'A' : 'B'),
                      style: TextStyle(
                        fontSize: reviewing ? 18 : 34,
                        fontWeight: FontWeight.w800,
                      ),
                    ),
                    if (!reviewing && !blind)
                      Text(
                        pair!.strengths[i] == 0
                            ? 'Original'
                            : '${(pair!.strengths[i] * 100).round()}% strength',
                        textAlign: TextAlign.center,
                      ),
                  ],
                ),
              ),
            ),
          ],
        ],
      );

  List<Widget> listeningView(bool running) => [
        Text(
          'Round $round of 2 · ${goal.label}',
          style:
              context.text.titleMedium?.copyWith(color: context.tokens.accent),
        ),
        const SizedBox(height: 10),
        heading('Which sounds better?'),
        const Text(
          'A plays for six seconds, then B. Tap either version to switch instantly. Listen to both before choosing.',
        ),
        const SizedBox(height: 20),
        sides(running),
        const SizedBox(height: 12),
        Text(
          reference!.sampled
              ? 'Levels matched using an estimate from this song’s spectrum.'
              : 'Levels matched using an estimated response across the frequency range.',
        ),
        const SizedBox(height: 22),
        action(
          side == null
              ? 'Choose a version'
              : 'I prefer ${side == 0 ? 'A' : 'B'}',
          heard == 3 && side != null && running ? prefer : null,
          'tuning_prefer',
        ),
        TextButton(
          onPressed: running ? () => listen(0, sequence: true) : null,
          child: const Text('Replay comparison'),
        ),
      ];

  List<Widget> reviewView(bool running, AudioFxState fx) {
    final original = reference!.before;
    final after = result!;
    final unchanged = strength == 0;
    final deviceKey = AudioFxNotifier.deviceKeyForOutput(output!);
    final previous = fx.deviceAssignments[deviceKey];
    final hasRule = fx.deviceAssignments.containsKey(
      'song:${ref.read(audioControllerProvider).currentTrack?.id}',
    );
    return [
      heading(unchanged ? 'Keep your current sound' : goal.label),
      Text(
        unchanged ? 'Your original settings are unchanged.' : goal.description,
      ),
      const SizedBox(height: 14),
      TuningResponseChart(before: original, after: after),
      const SizedBox(height: 12),
      if (goal == TuningGoal.space)
        Text(
          'Stereo width  ${(original.fx.stereoWidth * 100).round()}% → ${(after.fx.stereoWidth * 100).round()}% · The EQ curve stays the same.',
        ),
      if (!unchanged) ...[
        Text(
          'Preamp  ${original.fx.effectivePreampDb.toStringAsFixed(1)} → ${after.fx.preampDb.toStringAsFixed(1)} dB',
          style:
              context.text.titleMedium?.copyWith(fontWeight: FontWeight.w700),
        ),
        Text(
          after.risk
              ? 'Clipping risk remains. Reduce strength or lower your EQ boosts before saving.'
              : 'The preamp is adjusted to leave room for peaks. Estimated headroom is ${after.headroom.toStringAsFixed(1)} dB.',
          style: TextStyle(
            color: after.risk ? context.tokens.coral : context.tokens.inkMuted,
          ),
        ),
      ],
      if (detailed) ...[
        const SizedBox(height: 16),
        Text('Strength · ${((dragging ?? strength) * 100).round()}%'),
        Slider(
          key: const Key('tuning_strength'),
          value: dragging ?? strength,
          min: 0,
          max: 1.5,
          divisions: 15,
          onChanged: saving ? null : (v) => setState(() => dragging = v),
          onChangeEnd: (v) {
            if (reference != null) review(v, scrollToTop: false);
          },
        ),
        Text(
          'Estimated A/B level difference  ${pair!.differenceDb.toStringAsFixed(2)} dB',
        ),
      ],
      if (unchanged)
        action('Keep original', () => Navigator.pop(context), 'keep_original')
      else ...[
        if (running && pair!.matched) ...[
          const SizedBox(height: 16),
          sides(running, reviewing: true),
          const Text(
            'Preview levels are matched. Saving uses the compensated preamp shown above.',
          ),
        ],
        const SizedBox(height: 20),
        TextField(
          key: const Key('tuning_name'),
          controller: name,
          enabled: !saving,
          maxLength: 60,
          decoration: const InputDecoration(
            labelText: 'Preset name',
            border: OutlineInputBorder(),
          ),
        ),
        if (ref.watch(audioOutputProvider.select((s) => s.isSupported)))
          SwitchListTile(
            key: const Key('assign_tuning'),
            contentPadding: EdgeInsets.zero,
            title: Text('Use automatically on ${output!.name}'),
            subtitle: Text(
              previous == null
                  ? 'Apply this tuning when the output connects.'
                  : 'Turning this on replaces the device rule for ${previous.presetName}.',
            ),
            value: assign,
            onChanged: saving ? null : (v) => setState(() => assign = v),
          ),
        if (hasRule && assign)
          const Text(
            'The current song’s own preset takes priority over device settings.',
          ),
        const SizedBox(height: 12),
        action(
          saving ? 'Saving…' : 'Save preset',
          saving || after.risk ? null : save,
          'save_tuning',
        ),
      ],
    ];
  }
}

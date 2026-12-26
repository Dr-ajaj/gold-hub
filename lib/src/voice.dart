/// The microphone and the bars of a voice message in «رسائل الدعم».
library;

import 'dart:async';
import 'dart:math' as math;

import 'package:audioplayers/audioplayers.dart';
import 'package:flutter/foundation.dart';
import 'package:material_ui/material_ui.dart';
import 'package:path_provider/path_provider.dart';
import 'package:record/record.dart';
import 'package:file_selector/file_selector.dart' show XFile;

import 'voice_temp_web.dart' if (dart.library.io) 'voice_temp_io.dart';

/// The real microphone; tests give the screen their own.
class Mic {
  AudioRecorder? _rec;
  final _heard = <double>[];
  StreamSubscription<Amplitude>? _listen;
  final _levels = StreamController<double>.broadcast();

  /// How loud it is now (0..1), several times a second while recording.
  Stream<double> get levels => _levels.stream;

  /// The shape of the last recording.
  String get wave => waveOf(_heard);

  /// False when the permission is refused.
  Future<bool> start() async {
    final rec = _rec ??= AudioRecorder();
    if (!await rec.hasPermission()) return false;
    final encoder = await rec.isEncoderSupported(AudioEncoder.aacLc)
        ? AudioEncoder.aacLc
        : AudioEncoder.opus;
    final path = kIsWeb
        ? ''
        : '${(await getTemporaryDirectory()).path}/support_voice.${encoder == AudioEncoder.aacLc ? 'm4a' : 'ogg'}';
    await rec.start(
      RecordConfig(encoder: encoder, bitRate: 32000, numChannels: 1),
      path: path,
    );
    _heard.clear();
    _listen = rec.onAmplitudeChanged(const Duration(milliseconds: 90)).listen((a) {
      final v = loudness(a.current);
      _heard.add(v);
      _levels.add(v);
    }, onError: (_) {});
    return true;
  }

  Future<Uint8List?> stop() async {
    await _listen?.cancel();
    final path = await _rec?.stop();
    if (path == null) return null;
    final bytes = await XFile(path).readAsBytes();
    await deleteTemp(path);
    return bytes;
  }

  Future<void> cancel() async {
    await _listen?.cancel();
    await _rec?.cancel();
  }
}

/// What a recording's first bytes say it is (the players need it on the web).
String voiceMime(Uint8List b) {
  if (b.length > 4 && b[0] == 0x1A && b[1] == 0x45) return 'audio/webm';
  if (b.length > 4 && b[0] == 0x4F && b[1] == 0x67) return 'audio/ogg';
  return 'audio/mp4';
}

String clockOf(int s) => '${s ~/ 60}:${(s % 60).toString().padLeft(2, '0')}';

/// Bars of a recording in its bubble.
const waveBars = 32;

/// The loudness heard while recording (0..1), one hex digit per bar.
String waveOf(List<double> levels) {
  if (levels.isEmpty) return '';
  final n = math.min(waveBars, levels.length);
  return [
    for (var i = 0; i < n; i++)
      (levels.sublist(i * levels.length ~/ n, math.max(i * levels.length ~/ n + 1, (i + 1) * levels.length ~/ n)).reduce(math.max).clamp(0, 1) * 15).round().toRadixString(16),
  ].join();
}

/// A microphone level in dBFS as 0..1: a quiet room is about -50, speech near
/// the phone -30 to -8.
double loudness(double db) => db.isFinite ? ((db + 48) / 40).clamp(0.0, 1.0) : 0;

/// Bars of these heights (0..1), those before [played] in [on].
class WaveBars extends StatelessWidget {
  const WaveBars(this.levels, {super.key, required this.color, Color? on, this.played = 0}) : on = on ?? color;
  final List<double> levels;
  final Color color, on;

  /// How much was heard, 0..1.
  final double played;

  /// A recording from before v182 has no shape: these stand in.
  static const _plain = [6, 12, 9, 18, 14, 8, 20, 11, 16, 7, 13, 19, 10, 15, 8, 12, 6, 14, 9, 7];

  static List<double> of(String wave) => wave.isEmpty ? [for (final h in _plain) h / 20] : [for (final c in wave.split('')) int.parse(c, radix: 16) / 15];

  @override
  Widget build(BuildContext context) => SizedBox(
    height: 24,
    child: CustomPaint(painter: _WavePainter(levels, color, on, played, Directionality.of(context) == TextDirection.rtl), size: Size.infinite),
  );
}

class _WavePainter extends CustomPainter {
  const _WavePainter(this.levels, this.color, this.on, this.played, this.rtl);
  final List<double> levels;
  final Color color, on;
  final double played;
  final bool rtl;

  @override
  void paint(Canvas canvas, Size size) {
    if (levels.isEmpty) return;
    final step = size.width / levels.length, w = math.min(3.0, step * .62);
    for (var i = 0; i < levels.length; i++) {
      final h = 3 + levels[i].clamp(0, 1) * (size.height - 3);
      final x = (rtl ? levels.length - 1 - i : i) * step + step / 2;
      canvas.drawRRect(
        RRect.fromRectAndRadius(Rect.fromCenter(center: Offset(x, size.height / 2), width: w, height: h), Radius.circular(w / 2)),
        Paint()..color = (i + .5) / levels.length <= played ? on : color,
      );
    }
  }

  @override
  bool shouldRepaint(_WavePainter o) => o.levels != levels || o.played != played || o.color != color || o.on != on || o.rtl != rtl;
}

/// The last few seconds of the voice while it is recorded.
class LiveWave extends StatefulWidget {
  const LiveWave(this.levels, {super.key, required this.color});
  final Stream<double> levels;
  final Color color;
  @override
  State<LiveWave> createState() => _LiveWaveState();
}

class _LiveWaveState extends State<LiveWave> {
  static const _bars = 36;
  List<double> _heard = List.filled(_bars, 0);
  StreamSubscription<double>? _sub;

  @override
  void initState() {
    super.initState();
    _sub = widget.levels.listen((v) => setState(() => _heard = [..._heard.skip(1), v]));
  }

  @override
  void dispose() {
    _sub?.cancel();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => WaveBars(_heard, color: widget.color);
}

/// A recording in a bubble: tap to hear it, tap again to pause.
class VoiceNote extends StatefulWidget {
  const VoiceNote({super.key, required this.bytes, required this.seconds, required this.ink, this.wave = ''});
  final Uint8List bytes;
  final int seconds;
  final String wave;
  final Color ink;

  @override
  State<VoiceNote> createState() => _VoiceNoteState();
}

class _VoiceNoteState extends State<VoiceNote> {
  AudioPlayer? _player;
  bool _playing = false;
  double _played = 0;
  late final _levels = WaveBars.of(widget.wave);

  Future<void> _toggle() async {
    var p = _player;
    if (p == null) {
      p = _player = AudioPlayer();
      p.onPlayerStateChanged.listen((s) {
        if (mounted) setState(() => (_playing = s == PlayerState.playing, _played = s == PlayerState.completed ? 0 : _played));
      });
      p.onPositionChanged.listen((at) {
        if (mounted && _playing && widget.seconds > 0) setState(() => _played = (at.inMilliseconds / 1000 / widget.seconds).clamp(0, 1));
      });
    }
    try {
      if (_playing) {
        await p.pause();
      } else if (p.state == PlayerState.paused) {
        await p.resume();
      } else {
        await p.play(BytesSource(widget.bytes, mimeType: voiceMime(widget.bytes)));
      }
    } catch (_) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text('تعذّر تشغيل التسجيل')));
      }
    }
  }

  @override
  void dispose() {
    _player?.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => Row(
    mainAxisSize: MainAxisSize.min,
    children: [
      GestureDetector(
        onTap: _toggle,
        child: CircleAvatar(
          radius: 17,
          backgroundColor: widget.ink.withValues(alpha: .16),
          child: Icon(_playing ? Icons.pause_rounded : Icons.play_arrow_rounded, color: widget.ink),
        ),
      ),
      SizedBox(width: 10),
      SizedBox(width: 140, child: WaveBars(_levels, color: widget.ink.withValues(alpha: _played > 0 ? .35 : .65), on: widget.ink, played: _played)),
      SizedBox(width: 10),
      Text(clockOf(widget.seconds), style: TextStyle(color: widget.ink, fontSize: 12)),
    ],
  );
}

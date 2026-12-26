/// The microphone and the bars of a voice message in «رسائل الدعم».
library;

import 'dart:async';
import 'dart:typed_data';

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
    return true;
  }

  Future<Uint8List?> stop() async {
    final path = await _rec?.stop();
    if (path == null) return null;
    final bytes = await XFile(path).readAsBytes();
    await deleteTemp(path);
    return bytes;
  }

  Future<void> cancel() async => _rec?.cancel();
}

/// What a recording's first bytes say it is (the players need it on the web).
String voiceMime(Uint8List b) {
  if (b.length > 4 && b[0] == 0x1A && b[1] == 0x45) return 'audio/webm';
  if (b.length > 4 && b[0] == 0x4F && b[1] == 0x67) return 'audio/ogg';
  return 'audio/mp4';
}

String clockOf(int s) => '${s ~/ 60}:${(s % 60).toString().padLeft(2, '0')}';

class Wave extends StatelessWidget {
  const Wave(this.color, {super.key});
  final Color color;

  @override
  Widget build(BuildContext context) => SizedBox(
    height: 22,
    child: Row(
      mainAxisAlignment: MainAxisAlignment.spaceBetween,
      children: [
        for (final h in const [6.0, 12.0, 9.0, 18.0, 14.0, 8.0, 20.0, 11.0, 16.0, 7.0, 13.0, 19.0, 10.0, 15.0, 8.0, 12.0])
          Container(
            width: 2.5,
            height: h,
            decoration: BoxDecoration(color: color, borderRadius: BorderRadius.circular(2)),
          ),
      ],
    ),
  );
}

/// A recording in a bubble: tap to hear it, tap again to pause.
class VoiceNote extends StatefulWidget {
  const VoiceNote({super.key, required this.bytes, required this.seconds, required this.ink});
  final Uint8List bytes;
  final int seconds;
  final Color ink;

  @override
  State<VoiceNote> createState() => _VoiceNoteState();
}

class _VoiceNoteState extends State<VoiceNote> {
  AudioPlayer? _player;
  bool _playing = false;

  Future<void> _toggle() async {
    var p = _player;
    if (p == null) {
      p = _player = AudioPlayer();
      p.onPlayerStateChanged.listen((s) {
        if (mounted) setState(() => _playing = s == PlayerState.playing);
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
      SizedBox(width: 120, child: Wave(widget.ink.withValues(alpha: .65))),
      SizedBox(width: 10),
      Text(clockOf(widget.seconds), style: TextStyle(color: widget.ink, fontSize: 12)),
    ],
  );
}

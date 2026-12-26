import 'dart:async';
import 'dart:convert';

import 'package:audioplayers/audioplayers.dart';
import 'package:material_ui/material_ui.dart';
import 'package:record/record.dart';

import '../shell/ui.dart';
import '../theme.dart';
import 'voice_bytes.dart';

/// Longest voice note.
const voiceMaxSeconds = 60;

/// «تسجيل صوتي»: tap to record, tap again to stop. Gives back the clip as
/// base64 with its type.
class VoiceRecordButton extends StatefulWidget {
  const VoiceRecordButton({super.key, required this.onDone});
  final Future<void> Function(String base64, String mime) onDone;
  @override
  State<VoiceRecordButton> createState() => _VoiceRecordButtonState();
}

class _VoiceRecordButtonState extends State<VoiceRecordButton> {
  AudioRecorder? _rec;
  Timer? _limit;
  String _mime = 'audio/mp4';
  bool _on = false;

  Future<void> _toggle() async => _on ? _stop() : _start();

  Future<void> _start() async {
    try {
      final rec = _rec ??= AudioRecorder();
      if (!await rec.hasPermission())
        return _fail('لم يُسمح باستخدام الميكروفون');
      final aac = await rec.isEncoderSupported(AudioEncoder.aacLc);
      _mime = aac ? 'audio/mp4' : 'audio/webm';
      await rec.start(
        RecordConfig(
          encoder: aac ? AudioEncoder.aacLc : AudioEncoder.opus,
          bitRate: 32000,
          numChannels: 1,
        ),
        path: await voicePath(aac ? 'm4a' : 'webm'),
      );
      _limit = Timer(const Duration(seconds: voiceMaxSeconds), _stop);
      if (mounted) setState(() => _on = true);
    } catch (_) {
      _fail('تعذّر التسجيل');
    }
  }

  Future<void> _stop() async {
    _limit?.cancel();
    if (!_on) return;
    setState(() => _on = false);
    try {
      final path = await _rec!.stop();
      if (path == null) return;
      await widget.onDone(base64Encode(await voiceBytes(path)), _mime);
    } catch (_) {
      _fail('تعذّر حفظ التسجيل');
    }
  }

  void _fail(String text) {
    if (!mounted) return;
    ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(text)));
  }

  @override
  void dispose() {
    _limit?.cancel();
    _rec?.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => IconButton(
    key: const ValueKey('voiceRecord'),
    tooltip: _on ? 'إيقاف وحفظ' : 'تسجيل صوتي',
    onPressed: _toggle,
    icon: Icon(
      _on ? Icons.stop_circle : Icons.mic_none,
      color: _on ? HubColors.danger : HubColors.sand,
    ),
  );
}

/// «استمع» on a note that has a clip.
class VoicePlay extends StatefulWidget {
  const VoicePlay({super.key, required this.base64, required this.mime});
  final String base64, mime;
  @override
  State<VoicePlay> createState() => _VoicePlayState();
}

class _VoicePlayState extends State<VoicePlay> {
  AudioPlayer? _player;

  Future<void> _play() async {
    try {
      final p = _player ??= AudioPlayer();
      await p.stop();
      await p.play(await voiceSource(widget.base64, widget.mime));
    } catch (_) {
      if (!mounted) return;
      ScaffoldMessenger.of(context)
          .showSnackBar(const SnackBar(content: Text('تعذّر التشغيل')));
    }
  }

  @override
  void dispose() {
    _player?.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => ActText('استمع', onTap: _play);
}

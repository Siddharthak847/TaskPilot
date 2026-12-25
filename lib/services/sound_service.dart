import 'dart:io';

import 'package:audioplayers/audioplayers.dart';
import 'package:file_picker/file_picker.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter/services.dart';
import 'package:path_provider/path_provider.dart';

import '../models/task.dart';

/// Manages user-added songs for alarms and reminders: importing, local storage,
/// Android FileProvider URI resolution, previewing, and in-app alarm playback.
class SoundService {
  SoundService._();
  static final instance = SoundService._();

  static const _channel = MethodChannel('com.tether.tether/sound');
  final AudioPlayer _player = AudioPlayer();
  String? _playingId;
  final ValueNotifier<String?> playingId = ValueNotifier<String?>(null);

  static final _alarmAudioContext = AudioContext(
    android: AudioContextAndroid(
      isSpeakerphoneOn: false,
      stayAwake: true,
      contentType: AndroidContentType.music,
      usageType: AndroidUsageType.alarm,
      audioFocus: AndroidAudioFocus.gainTransient,
    ),
  );

  static final _previewAudioContext = AudioContext(
    android: AudioContextAndroid(
      contentType: AndroidContentType.music,
      usageType: AndroidUsageType.media,
      audioFocus: AndroidAudioFocus.gainTransientMayDuck,
    ),
  );

  /// Opens the system audio/file picker, copies the chosen song into app
  /// storage, and returns a [SavedSound] ready to store in [Settings].
  Future<SavedSound?> pickAndImport() async {
    final files = await FilePicker.pickFiles(type: FileType.audio);
    final picked = files.firstOrNull;
    final srcPath = picked?.path;
    if (picked == null || srcPath == null) return null;

    final dir = await getApplicationSupportDirectory();
    final soundsDir = Directory('${dir.path}${Platform.pathSeparator}tether_sounds');
    if (!await soundsDir.exists()) {
      await soundsDir.create(recursive: true);
    }

    final id = DateTime.now().microsecondsSinceEpoch.toRadixString(36);
    final rawName = picked.name;
    final safeName = rawName.replaceAll(RegExp(r'[^\w.\-]+'), '_');
    final destPath = '${soundsDir.path}${Platform.pathSeparator}${id}_$safeName';

    await File(srcPath).copy(destPath);
    final contentUri = await _getContentUri(destPath);

    return SavedSound(
      id: id,
      name: rawName,
      filePath: destPath,
      contentUri: contentUri,
    );
  }

  Future<String?> _getContentUri(String filePath) async {
    if (!Platform.isAndroid) return null;
    try {
      return await _channel.invokeMethod<String>('getContentUri', {'path': filePath});
    } catch (e) {
      debugPrint('Tether: could not resolve content URI for $filePath: $e');
      return null;
    }
  }

  Future<void> deleteFile(SavedSound sound) async {
    if (_playingId == sound.id) await stop();
    try {
      final f = File(sound.filePath);
      if (await f.exists()) await f.delete();
    } catch (e) {
      debugPrint('Tether: could not delete sound file: $e');
    }
  }

  /// Toggles preview playback of [sound] (used in Settings / Task Editor).
  Future<void> togglePreview(SavedSound sound) async {
    if (_playingId == sound.id) {
      await stop();
      return;
    }
    await stop();
    final f = File(sound.filePath);
    if (!await f.exists()) return;
    _playingId = sound.id;
    playingId.value = sound.id;
    _player.onPlayerComplete.first.then((_) {
      if (_playingId == sound.id) {
        _playingId = null;
        playingId.value = null;
      }
    });
    await _player.setAudioContext(_previewAudioContext);
    await _player.setReleaseMode(ReleaseMode.stop);
    await _player.play(DeviceFileSource(sound.filePath));
  }

  /// Loops [sound] on the alarm audio stream while [RingScreen] is open.
  Future<void> playAlarm(SavedSound sound) async {
    await stop();
    final f = File(sound.filePath);
    if (!await f.exists()) return;
    _playingId = sound.id;
    playingId.value = sound.id;
    await _player.setAudioContext(_alarmAudioContext);
    await _player.setReleaseMode(ReleaseMode.loop);
    await _player.play(DeviceFileSource(sound.filePath));
  }

  Future<void> stop() async {
    _playingId = null;
    playingId.value = null;
    try {
      await _player.stop();
    } catch (_) {}
  }
}


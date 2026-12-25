import 'package:flutter/material.dart';

import '../../models/task.dart';
import '../../services/sound_service.dart';
import '../../state/task_store.dart';
import '../theme.dart';

/// Opens a bottom sheet to pick an existing saved song, import a new song from
/// the device, preview songs, or reset to the default sound.
///
/// Returns `null` if dismissed without changing, or a [_Picked] wrapper (or
/// calls [onSelected] directly when an option is chosen).
Future<void> showSongPickerSheet({
  required BuildContext context,
  required TaskStore store,
  required String title,
  required String? selectedId,
  required String defaultLabel,
  required Future<void> Function(String? soundId) onSelected,
}) {
  return showModalBottomSheet<void>(
    context: context,
    isScrollControlled: true,
    useSafeArea: true,
    builder: (_) => _SongPickerSheet(
      store: store,
      title: title,
      selectedId: selectedId,
      defaultLabel: defaultLabel,
      onSelected: onSelected,
    ),
  ).whenComplete(SoundService.instance.stop);
}

class _SongPickerSheet extends StatefulWidget {
  const _SongPickerSheet({
    required this.store,
    required this.title,
    required this.selectedId,
    required this.defaultLabel,
    required this.onSelected,
  });

  final TaskStore store;
  final String title;
  final String? selectedId;
  final String defaultLabel;
  final Future<void> Function(String? soundId) onSelected;

  @override
  State<_SongPickerSheet> createState() => _SongPickerSheetState();
}

class _SongPickerSheetState extends State<_SongPickerSheet> {
  late String? _current = widget.selectedId;
  bool _importing = false;

  Future<void> _importSong() async {
    if (_importing) return;
    setState(() => _importing = true);
    try {
      final sound = await SoundService.instance.pickAndImport();
      if (sound == null || !mounted) return;
      await widget.store.updateSettings((s) => s.sounds.add(sound));
      setState(() => _current = sound.id);
      await widget.onSelected(sound.id);
      if (mounted) Navigator.pop(context);
    } catch (e) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(content: Text('Could not add song: $e')),
        );
      }
    } finally {
      if (mounted) setState(() => _importing = false);
    }
  }

  Future<void> _deleteSong(SavedSound sound) async {
    await SoundService.instance.deleteFile(sound);
    await widget.store.updateSettings((s) {
      s.sounds.removeWhere((x) => x.id == sound.id);
      if (s.alarmSoundId == sound.id) s.alarmSoundId = null;
      if (s.reminderSoundId == sound.id) s.reminderSoundId = null;
      for (final t in widget.store.tasks) {
        if (t.soundId == sound.id) t.soundId = null;
      }
    });
    if (_current == sound.id) {
      setState(() => _current = null);
      await widget.onSelected(null);
    }
  }

  @override
  Widget build(BuildContext context) {
    final c = context.c;
    return ListenableBuilder(
      listenable: widget.store,
      builder: (context, _) {
        final sounds = widget.store.settings.sounds;
        return Padding(
          padding: const EdgeInsets.fromLTRB(20, 0, 20, 24),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Text(widget.title, style: display(context, 22)),
              const SizedBox(height: 12),
              FilledButton.icon(
                onPressed: _importing ? null : _importSong,
                icon: _importing
                    ? const SizedBox(
                        width: 18,
                        height: 18,
                        child: CircularProgressIndicator(strokeWidth: 2),
                      )
                    : const Icon(Icons.library_music_rounded),
                label: Text(_importing ? 'Adding song...' : 'Add song from phone'),
              ),
              const SizedBox(height: 12),
              ListTile(
                shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(12)),
                selected: _current == null,
                selectedTileColor: c.surface2,
                leading: Icon(_current == null ? Icons.radio_button_checked : Icons.radio_button_off),
                title: Text(widget.defaultLabel, style: const TextStyle(fontWeight: FontWeight.w600)),
                onTap: () async {
                  await widget.onSelected(null);
                  if (context.mounted) Navigator.pop(context);
                },
              ),
              if (sounds.isNotEmpty) ...[
                const SizedBox(height: 4),
                Flexible(
                  child: ListView.builder(
                    shrinkWrap: true,
                    itemCount: sounds.length,
                    itemBuilder: (context, i) {
                      final sound = sounds[i];
                      final selected = _current == sound.id;
                      return ValueListenableBuilder<String?>(
                        valueListenable: SoundService.instance.playingId,
                        builder: (context, playing, _) {
                          final isPlaying = playing == sound.id;
                          return ListTile(
                            shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(12)),
                            selected: selected,
                            selectedTileColor: c.surface2,
                            leading: Icon(selected ? Icons.radio_button_checked : Icons.radio_button_off),
                            title: Text(sound.name, maxLines: 1, overflow: TextOverflow.ellipsis),
                            trailing: Row(
                              mainAxisSize: MainAxisSize.min,
                              children: [
                                IconButton(
                                  tooltip: isPlaying ? 'Stop' : 'Preview',
                                  icon: Icon(isPlaying ? Icons.stop_rounded : Icons.play_arrow_rounded),
                                  onPressed: () => SoundService.instance.togglePreview(sound),
                                ),
                                IconButton(
                                  tooltip: 'Remove song',
                                  icon: Icon(Icons.delete_outline_rounded, color: c.danger),
                                  onPressed: () => _deleteSong(sound),
                                ),
                              ],
                            ),
                            onTap: () async {
                              await widget.onSelected(sound.id);
                              if (context.mounted) Navigator.pop(context);
                            },
                          );
                        },
                      );
                    },
                  ),
                ),
              ],
            ],
          ),
        );
      },
    );
  }
}


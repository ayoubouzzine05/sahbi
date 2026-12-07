import 'dart:async';
import 'dart:typed_data';

import 'package:camera/camera.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';

import '../../core/providers.dart';
import '../../core/theme.dart';
import '../../core/zellige.dart';
import '../../l10n/app_localizations.dart';
import '../vision/vision_controller.dart';
import 'family_lines.dart';
import 'family_store.dart';

String relationLabel(String key, String locale) {
  final r = familyRelations[key];
  if (r == null) return '';
  return locale == 'ar' ? r.ar : r.latin;
}

/// Family faces (roadmap step 5): who MIMO knows, add / rename / delete.
class FamilyScreen extends ConsumerWidget {
  const FamilyScreen({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final l = L10n.of(context);
    final store = ref.watch(familyStoreProvider);
    final s = ref.watch(settingsProvider);
    final locale = s.uiLocale;
    return Scaffold(
      appBar: AppBar(title: Text(l.familyTitle)),
      floatingActionButton: FloatingActionButton.extended(
        key: const Key('family_add'),
        onPressed: store.people.length >= FamilyStore.maxPeople
            ? null
            : () => Navigator.of(context).push(
                MaterialPageRoute<void>(builder: (_) => const EnrollScreen()),
              ),
        icon: const Icon(Icons.person_add_alt_1_rounded),
        label: Text(l.familyAdd),
      ),
      body: ZelligeBackground(
        child: ListView(
          padding: const EdgeInsets.fromLTRB(16, 16, 16, 96),
          children: [
            ZelligeCard(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    l.familyIntro,
                    style: const TextStyle(
                      color: SahbiColors.textSecondary,
                      height: 1.45,
                    ),
                  ),
                  SwitchListTile(
                    key: const Key('recognize_family_switch'),
                    contentPadding: EdgeInsets.zero,
                    title: Text(l.recognizeFamilyTitle),
                    subtitle: Text(
                      l.recognizeFamilySubtitle,
                      style: const TextStyle(fontSize: 12),
                    ),
                    value: s.recognizeFamily,
                    onChanged: (v) => ref
                        .read(settingsProvider.notifier)
                        .update((x) => x.copyWith(recognizeFamily: v)),
                  ),
                  Text(
                    l.familyVoiceTip,
                    style: const TextStyle(fontSize: 12, height: 1.4),
                  ),
                ],
              ),
            ),
            const SizedBox(height: 12),
            if (!store.loaded)
              const Center(child: ZelligeLoader())
            else if (store.people.isEmpty)
              Padding(
                padding: const EdgeInsets.all(24),
                child: Center(child: Text(l.familyEmpty)),
              )
            else
              ZelligeCard(
                child: Column(
                  children: [
                    for (final p in store.people)
                      ListTile(
                        contentPadding: EdgeInsets.zero,
                        leading: CircleAvatar(
                          child: Text(
                            p.name.isEmpty ? '?' : p.name.characters.first,
                          ),
                        ),
                        title: Text(p.name),
                        subtitle: Text(
                          [
                            if (p.relation.isNotEmpty)
                              relationLabel(p.relation, locale),
                            '${p.samples.length} ${l.familyFacesOk}',
                          ].join(' · '),
                          style: const TextStyle(fontSize: 12),
                        ),
                        trailing: PopupMenuButton<String>(
                          onSelected: (v) async {
                            if (v == 'more') {
                              await Navigator.of(context).push(
                                MaterialPageRoute<void>(
                                  builder: (_) => EnrollScreen(existing: p),
                                ),
                              );
                            } else if (v == 'delete') {
                              await store.delete(p.id);
                            }
                          },
                          itemBuilder: (_) => [
                            PopupMenuItem(
                              value: 'more',
                              child: Text(l.familyAddPhotos),
                            ),
                            PopupMenuItem(
                              value: 'delete',
                              child: Text(l.deleteItem),
                            ),
                          ],
                        ),
                      ),
                  ],
                ),
              ),
            if (store.people.isNotEmpty) ...[
              const SizedBox(height: 12),
              Align(
                alignment: AlignmentDirectional.centerStart,
                child: TextButton.icon(
                  key: const Key('family_delete_all'),
                  icon: const Icon(Icons.delete_forever_outlined),
                  label: Text(l.familyDeleteAll),
                  onPressed: () async {
                    final ok = await showDialog<bool>(
                      context: context,
                      builder: (ctx) => AlertDialog(
                        title: Text(l.familyDeleteAll),
                        actions: [
                          TextButton(
                            onPressed: () => Navigator.pop(ctx, false),
                            child: Text(l.cancel),
                          ),
                          FilledButton(
                            onPressed: () => Navigator.pop(ctx, true),
                            child: Text(l.deleteAll),
                          ),
                        ],
                      ),
                    );
                    if (ok == true) await store.deleteAll();
                  },
                ),
              ),
            ],
          ],
        ),
      ),
    );
  }
}

/// Adds a person (or more pictures of [existing]): front camera preview,
/// 5 pictures, each turned into face numbers on the phone.
class EnrollScreen extends ConsumerStatefulWidget {
  const EnrollScreen({super.key, this.existing});
  final FamilyMember? existing;

  @override
  ConsumerState<EnrollScreen> createState() => _EnrollScreenState();
}

class _EnrollScreenState extends ConsumerState<EnrollScreen> {
  late final TextEditingController _name = TextEditingController(
    text: widget.existing?.name ?? '',
  );
  late String _relation = widget.existing?.relation ?? '';
  VisionController? _vision;
  VisionCamera? _cam;
  bool _opening = true;
  bool _capturing = false;
  String? _error;
  final _samples = <Float32List>[];

  static const _shots = 5;

  @override
  void initState() {
    super.initState();
    unawaited(_open());
  }

  Future<void> _open() async {
    final v = ref.read(visionProvider);
    _vision = v;
    final c = await v.acquire(
      VisionOwner.inspect,
      lens: CameraLens.front,
      preset: ResolutionPreset.medium,
      onRevoked: () {
        if (mounted) setState(() => _cam = null);
      },
    );
    if (!mounted) {
      if (c != null) unawaited(v.release(VisionOwner.inspect));
      return;
    }
    setState(() {
      _cam = c;
      _opening = false;
      if (c == null) _error = L10n.of(context).familyNoCamera;
    });
  }

  @override
  void dispose() {
    _name.dispose();
    final v = _vision;
    if (v != null) unawaited(v.release(VisionOwner.inspect));
    super.dispose();
  }

  Future<void> _capture() async {
    final cam = _cam;
    if (cam == null || _capturing) return;
    final watch = ref.read(familyWatchProvider);
    setState(() {
      _capturing = true;
      _error = null;
    });
    var got = 0;
    for (var i = 0; i < _shots + 3 && got < _shots; i++) {
      final jpeg = await cam.grab();
      if (!mounted) return;
      if (jpeg != null) {
        final s = await watch.scanNow(jpeg);
        final e = s.embedding;
        if (e != null) {
          _samples.add(e);
          got++;
          if (mounted) setState(() {});
        }
      }
      await Future<void>.delayed(const Duration(milliseconds: 500));
    }
    if (!mounted) return;
    setState(() {
      _capturing = false;
      if (got == 0) _error = L10n.of(context).familyNoFace;
    });
  }

  Future<void> _save() async {
    final l = L10n.of(context);
    final nav = Navigator.of(context);
    final messenger = ScaffoldMessenger.of(context);
    final store = ref.read(familyStoreProvider);
    final ex = widget.existing;
    if (ex != null && _name.text.trim() != ex.name) {
      await store.update(ex.id, name: _name.text.trim());
    }
    final p = await store.enroll(
      _name.text,
      List.of(_samples),
      relation: _relation,
    );
    if (p == null) {
      messenger.showSnackBar(SnackBar(content: Text(l.familyFull)));
      return;
    }
    ref.read(familyWatchProvider).markGreeted(p.id);
    ref.read(actionLogProvider).add('family', 'enrolled', p.name);
    nav.pop();
  }

  @override
  Widget build(BuildContext context) {
    final l = L10n.of(context);
    final locale = ref.watch(settingsProvider).uiLocale;
    final ctl = _cam?.controller;
    final canSave = _samples.isNotEmpty && _name.text.trim().isNotEmpty;
    return Scaffold(
      appBar: AppBar(
        title: Text(widget.existing == null ? l.familyAdd : l.familyAddPhotos),
      ),
      body: ZelligeBackground(
        child: ListView(
          padding: const EdgeInsets.all(16),
          children: [
            AspectRatio(
              aspectRatio: 3 / 4,
              child: ClipRRect(
                borderRadius: BorderRadius.circular(16),
                child: ColoredBox(
                  color: Colors.black,
                  child: _opening
                      ? const Center(child: ZelligeLoader())
                      : (ctl != null && ctl.value.isInitialized)
                      ? FittedBox(
                          fit: BoxFit.cover,
                          child: SizedBox(
                            width: ctl.value.previewSize?.height ?? 300,
                            height: ctl.value.previewSize?.width ?? 400,
                            child: CameraPreview(ctl),
                          ),
                        )
                      : Center(
                          child: Padding(
                            padding: const EdgeInsets.all(24),
                            child: Text(
                              _error ?? l.familyNoCamera,
                              textAlign: TextAlign.center,
                              style: const TextStyle(color: Colors.white),
                            ),
                          ),
                        ),
                ),
              ),
            ),
            const SizedBox(height: 12),
            Text(l.familyEnrollHint, style: const TextStyle(height: 1.4)),
            if (_error != null && ctl != null) ...[
              const SizedBox(height: 8),
              Text(_error!, style: const TextStyle(color: SahbiColors.amber)),
            ],
            const SizedBox(height: 12),
            Row(
              children: [
                Expanded(
                  child: FilledButton.icon(
                    key: const Key('family_capture'),
                    onPressed: _cam == null || _capturing ? null : _capture,
                    icon: _capturing
                        ? const SizedBox(
                            width: 18,
                            height: 18,
                            child: CircularProgressIndicator(strokeWidth: 2),
                          )
                        : const Icon(Icons.camera_front_rounded),
                    label: Text(l.familyCapture),
                  ),
                ),
                const SizedBox(width: 12),
                Text('${_samples.length}/$_shots ${l.familyFacesOk}'),
              ],
            ),
            const SizedBox(height: 16),
            ZelligeCard(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  TextField(
                    key: const Key('family_name'),
                    controller: _name,
                    maxLength: 24,
                    decoration: InputDecoration(labelText: l.familyName),
                    onChanged: (_) => setState(() {}),
                  ),
                  Text(l.familyRelation),
                  DropdownButton<String>(
                    key: const Key('family_relation'),
                    isExpanded: true,
                    value: familyRelations.containsKey(_relation)
                        ? _relation
                        : '',
                    items: [
                      DropdownMenuItem(value: '', child: Text(l.relationNone)),
                      for (final k in familyRelations.keys)
                        DropdownMenuItem(
                          value: k,
                          child: Text(relationLabel(k, locale)),
                        ),
                    ],
                    onChanged: (v) => setState(() => _relation = v ?? ''),
                  ),
                ],
              ),
            ),
            const SizedBox(height: 16),
            FilledButton(
              key: const Key('family_save'),
              onPressed: canSave ? _save : null,
              child: Text(l.save),
            ),
          ],
        ),
      ),
    );
  }
}

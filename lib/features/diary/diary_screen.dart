import 'dart:typed_data';

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';

import '../../core/providers.dart';
import '../../core/theme.dart';
import '../../core/zellige.dart';
import '../../l10n/app_localizations.dart';
import 'diary_book.dart';

/// MIMO's diary (roadmap step 5): one card per day, newest first.
class DiaryScreen extends ConsumerWidget {
  const DiaryScreen({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final l = L10n.of(context);
    final book = ref.watch(diaryProvider);
    final s = ref.watch(settingsProvider);
    final notifier = ref.read(settingsProvider.notifier);
    final arabic = s.uiLocale == 'ar';
    final today = DiaryBook.dateKey(DateTime.now());
    final days = book.days.where((d) => !d.isEmpty).toList();
    return Scaffold(
      appBar: AppBar(title: Text(l.diaryTitle)),
      body: ZelligeBackground(
        child: ListView(
          padding: const EdgeInsets.all(16),
          children: [
            ZelligeCard(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    l.diaryIntro,
                    style: const TextStyle(
                      color: SahbiColors.textSecondary,
                      height: 1.45,
                    ),
                  ),
                  SwitchListTile(
                    key: const Key('diary_switch'),
                    contentPadding: EdgeInsets.zero,
                    title: Text(l.diaryEnabledTitle),
                    value: s.diaryEnabled,
                    onChanged: (v) =>
                        notifier.update((x) => x.copyWith(diaryEnabled: v)),
                  ),
                  SwitchListTile(
                    key: const Key('diary_photos_switch'),
                    contentPadding: EdgeInsets.zero,
                    title: Text(l.diaryPhotosTitle),
                    subtitle: Text(
                      l.diaryPhotosSubtitle,
                      style: const TextStyle(fontSize: 12),
                    ),
                    value: s.diaryPhotos,
                    onChanged: s.diaryEnabled
                        ? (v) =>
                              notifier.update((x) => x.copyWith(diaryPhotos: v))
                        : null,
                  ),
                  SwitchListTile(
                    key: const Key('dreams_switch'),
                    contentPadding: EdgeInsets.zero,
                    title: Text(l.dreamsTitle),
                    subtitle: Text(
                      l.dreamsSubtitle,
                      style: const TextStyle(fontSize: 12),
                    ),
                    value: s.dreams,
                    onChanged: (v) =>
                        notifier.update((x) => x.copyWith(dreams: v)),
                  ),
                ],
              ),
            ),
            const SizedBox(height: 12),
            if (!book.loaded)
              const Center(child: ZelligeLoader())
            else if (days.isEmpty)
              Padding(
                padding: const EdgeInsets.all(24),
                child: Center(child: Text(l.diaryEmpty)),
              )
            else
              for (final d in days) ...[
                _DayCard(
                  day: d,
                  title: d.date == today
                      ? '${l.diaryToday} · ${d.date}'
                      : d.date,
                  isToday: d.date == today,
                  arabic: arabic,
                  book: book,
                  deleteLabel: l.diaryDeleteDay,
                ),
                const SizedBox(height: 10),
              ],
            if (days.isNotEmpty)
              Align(
                alignment: AlignmentDirectional.centerStart,
                child: TextButton.icon(
                  key: const Key('diary_delete_all'),
                  icon: const Icon(Icons.delete_forever_outlined),
                  label: Text(l.deleteAll),
                  onPressed: () async {
                    final ok = await showDialog<bool>(
                      context: context,
                      builder: (ctx) => AlertDialog(
                        title: Text(l.deleteAll),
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
                    if (ok == true) await book.deleteAll();
                  },
                ),
              ),
          ],
        ),
      ),
    );
  }
}

class _DayCard extends StatelessWidget {
  const _DayCard({
    required this.day,
    required this.title,
    required this.isToday,
    required this.arabic,
    required this.book,
    required this.deleteLabel,
  });

  final DiaryDay day;
  final String title;
  final bool isToday;
  final bool arabic;
  final DiaryBook book;
  final String deleteLabel;

  @override
  Widget build(BuildContext context) {
    final line = DiaryBook.summary(day, isToday: isToday);
    return ZelligeCard(
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Expanded(
                child: Text(
                  title,
                  style: Theme.of(context).textTheme.titleSmall,
                ),
              ),
              IconButton(
                tooltip: deleteLabel,
                icon: const Icon(Icons.delete_outline_rounded, size: 20),
                onPressed: () => book.deleteDay(day.date),
              ),
            ],
          ),
          Text(
            arabic ? line.darijaAr : line.darijaLatin,
            style: const TextStyle(height: 1.45),
          ),
          if (day.photos.isNotEmpty) ...[
            const SizedBox(height: 8),
            SizedBox(
              height: 96,
              child: ListView.separated(
                scrollDirection: Axis.horizontal,
                itemCount: day.photos.length,
                separatorBuilder: (_, _) => const SizedBox(width: 8),
                itemBuilder: (_, i) => _Photo(book: book, name: day.photos[i]),
              ),
            ),
          ],
        ],
      ),
    );
  }
}

class _Photo extends StatelessWidget {
  const _Photo({required this.book, required this.name});
  final DiaryBook book;
  final String name;

  @override
  Widget build(BuildContext context) => FutureBuilder<Uint8List?>(
    future: book.photo(name),
    builder: (context, snap) {
      final b = snap.data;
      return ClipRRect(
        borderRadius: BorderRadius.circular(10),
        child: SizedBox(
          width: 96,
          height: 96,
          child: b == null
              ? const ColoredBox(color: Colors.black26)
              : Image.memory(b, fit: BoxFit.cover),
        ),
      );
    },
  );
}

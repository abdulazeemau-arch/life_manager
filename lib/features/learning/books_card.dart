import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../app/theme.dart';
import '../../data/models.dart';
import '../../domain/dates.dart';
import '../../shared/widgets.dart';
import '../../state/providers.dart';

final booksProvider = FutureProvider<List<Book>>((ref) async {
  ref.watch(revisionProvider);
  return ref.watch(reposProvider).books.all();
});

/// Reading list with progress.
class BooksCard extends ConsumerWidget {
  const BooksCard({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final pal = Pal.of(context);
    final year = today().year;
    return AppCard(
      child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
        CardHeader('Reading list', trailing: TextButton(onPressed: () => showBookEditor(context, ref), child: const Text('Add'))),
        asyncView(ref.watch(booksProvider), (books) {
          if (books.isEmpty) return const EmptyHint('Add the books you are reading or want to read.');
          final finishedThisYear = books.where((b) => b.status == BookStatus.finished && (b.finishedOn ?? '').startsWith('$year')).length;
          return Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
            Text('$finishedThisYear finished in $year', style: TextStyle(fontSize: 12, color: pal.text2)),
            const SizedBox(height: 8),
            for (final b in books)
              HBarRow(
                label: '${b.status == BookStatus.finished ? '✅' : b.status == BookStatus.reading ? '📖' : '🔖'} ${b.title}',
                valueText: b.status == BookStatus.finished
                    ? 'Finished'
                    : b.totalPages == null
                        ? (b.status == BookStatus.toRead ? 'To read' : 'Reading')
                        : '${b.pagesRead}/${b.totalPages}',
                fraction: b.progress,
                color: b.status == BookStatus.finished ? Pal.good : null,
                onTap: () => _actions(context, ref, b),
              ),
          ]);
        }),
      ]),
    );
  }

  void _actions(BuildContext context, WidgetRef ref, Book b) {
    showModalBottomSheet<void>(
      context: context,
      showDragHandle: true,
      builder: (sheet) => SafeArea(
        child: Column(mainAxisSize: MainAxisSize.min, children: [
          Text(b.title, style: const TextStyle(fontSize: 18, fontWeight: FontWeight.w700)),
          if (b.status != BookStatus.finished)
            ListTile(
              leading: const Icon(Icons.bookmark_add_outlined),
              title: const Text('Update pages read'),
              onTap: () async {
                Navigator.pop(sheet);
                final v = await promptText(context, 'Pages read', initial: '${b.pagesRead}', keyboardType: TextInputType.number);
                final n = int.tryParse(v ?? '');
                if (n == null) return;
                final finished = b.totalPages != null && n >= b.totalPages!;
                await ref.read(reposProvider).books.save(b.copyWith(
                      pagesRead: n,
                      status: finished ? BookStatus.finished : BookStatus.reading,
                      finishedOn: finished ? ymd(today()) : null,
                    ));
                await afterChange(ref);
              },
            ),
          if (b.status != BookStatus.finished)
            ListTile(
              leading: const Icon(Icons.check_circle_outline),
              title: const Text('Mark as finished'),
              onTap: () async {
                Navigator.pop(sheet);
                await ref.read(reposProvider).books.save(b.copyWith(status: BookStatus.finished, finishedOn: ymd(today()), pagesRead: b.totalPages ?? b.pagesRead));
                await afterChange(ref);
                if (context.mounted) showSnack(context, '📚 Finished "${b.title}"!');
              },
            ),
          ListTile(
            leading: const Icon(Icons.delete_outline),
            title: const Text('Delete'),
            onTap: () async {
              Navigator.pop(sheet);
              await ref.read(reposProvider).books.delete(b.id!);
              await afterChange(ref);
            },
          ),
        ]),
      ),
    );
  }
}

Future<void> showBookEditor(BuildContext context, WidgetRef ref) async {
  final title = TextEditingController();
  final author = TextEditingController();
  final pages = TextEditingController();
  var status = BookStatus.reading;
  final ok = await showDialog<bool>(
    context: context,
    builder: (c) => StatefulBuilder(
      builder: (c, setState) => AlertDialog(
        title: const Text('Add book'),
        content: SingleChildScrollView(
          child: Column(mainAxisSize: MainAxisSize.min, children: [
            TextField(controller: title, autofocus: true, decoration: const InputDecoration(labelText: 'Title'), textCapitalization: TextCapitalization.words),
            const SizedBox(height: 8),
            TextField(controller: author, decoration: const InputDecoration(labelText: 'Author (optional)')),
            const SizedBox(height: 8),
            TextField(controller: pages, keyboardType: TextInputType.number, decoration: const InputDecoration(labelText: 'Total pages (optional)')),
            const SizedBox(height: 8),
            LabeledDropdown<String>(
              label: 'Status',
              value: status,
              items: const {BookStatus.reading: 'Reading', BookStatus.toRead: 'Want to read'},
              onChanged: (v) => setState(() => status = v),
            ),
          ]),
        ),
        actions: [
          TextButton(onPressed: () => Navigator.pop(c, false), child: const Text('Cancel')),
          TextButton(onPressed: () => Navigator.pop(c, true), child: const Text('Add')),
        ],
      ),
    ),
  );
  if (ok != true || title.text.trim().isEmpty) return;
  await ref.read(reposProvider).books.save(Book(
        title: title.text.trim(),
        author: author.text.trim().isEmpty ? null : author.text.trim(),
        totalPages: int.tryParse(pages.text.trim()),
        status: status,
        startedOn: status == BookStatus.reading ? ymd(today()) : null,
      ));
  await afterChange(ref);
}

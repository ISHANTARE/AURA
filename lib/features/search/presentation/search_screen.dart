import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../core/providers.dart';
import '../../../core/theme/app_theme.dart';
import '../../../core/widgets/feedback.dart';
import '../../../core/widgets/layout.dart';
import '../../../database/app_database.dart';
import '../../items/presentation/item_tile.dart';

/// Results follow the items, so something completed here changes at once.
final _resultsProvider =
    FutureProvider.autoDispose.family<List<Item>, String>((ref, query) {
  ref.watch(itemsProvider);
  return ref.watch(databaseProvider).itemDao.search(query);
});

class SearchScreen extends ConsumerStatefulWidget {
  const SearchScreen({super.key});

  @override
  ConsumerState<SearchScreen> createState() => _SearchScreenState();
}

class _SearchScreenState extends ConsumerState<SearchScreen> {
  final _controller = TextEditingController();
  Timer? _timer;
  String _query = '';

  @override
  void dispose() {
    _timer?.cancel();
    _controller.dispose();
    super.dispose();
  }

  void _changed(String text) {
    _timer?.cancel();
    _timer = Timer(const Duration(milliseconds: 200),
        () => setState(() => _query = text.trim()));
  }

  @override
  Widget build(BuildContext context) => Scaffold(
        appBar: AppBar(
          titleSpacing: 0,
          title: Named('Search',
              child: TextField(
                controller: _controller,
                autofocus: true,
                textInputAction: TextInputAction.search,
                onChanged: _changed,
                decoration: InputDecoration(
                  hintText: 'Search tasks and notes',
                  filled: false,
                  enabledBorder: InputBorder.none,
                  focusedBorder: InputBorder.none,
                  suffixIcon: IconAction(
                    'Clear',
                    Icons.close,
                    onPressed: () {
                      _controller.clear();
                      _changed('');
                    },
                  ),
                ),
              )),
        ),
        body: _query.isEmpty
            ? const Notice(
                icon: Icons.search,
                title: 'Search everything',
                text: 'Titles, notes, and what you said when you saved it.',
              )
            : Live(ref.watch(_resultsProvider(_query)), builder: (items) {
                if (items.isEmpty) {
                  return Notice(
                      icon: Icons.search_off,
                      title: 'Nothing found for “$_query”');
                }
                return PageList(children: [
                  const SizedBox(height: Gaps.s),
                  CardGroup(children: [
                    for (final item in items)
                      ItemTile(item, key: ValueKey(item.id)),
                  ]),
                  if (items.length == ItemDao.searchLimit)
                    Padding(
                      padding: const EdgeInsets.all(Gaps.l),
                      child: Text(
                        'These are the first ${ItemDao.searchLimit}. Type more '
                        'to find the others.',
                        textAlign: TextAlign.center,
                        style: Theme.of(context).textTheme.bodySmall,
                      ),
                    ),
                ]);
              }),
      );
}

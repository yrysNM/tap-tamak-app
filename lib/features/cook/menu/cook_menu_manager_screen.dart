import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';

import '../../../core/api/api_exception.dart';
import '../../../core/i18n/i18n.dart';
import '../../../core/theme/app_colors.dart';
import '../../../core/utils/format.dart';
import '../../../core/widgets/app_widgets.dart';
import '../../../core/widgets/common.dart';
import '../../cooks/data/cook_models.dart';
import '../data/cook_api.dart';
import 'dish_form_screen.dart';

final _historyProvider = FutureProvider.autoDispose((ref) {
  final now = DateTime.now().toUtc();
  return ref
      .watch(cookApiProvider)
      .menuHistory(from: now.subtract(const Duration(days: 30)), to: now);
});

/// Cook menu: today's menu, dish catalog and last 30 days of menus.
class CookMenuManagerScreen extends ConsumerWidget {
  const CookMenuManagerScreen({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    return DefaultTabController(
      length: 3,
      child: Scaffold(
        appBar: AppBar(
          title: Text(context.t('l_Menu')),
          bottom: PillTabBar(
            tabs: [
              Tab(text: context.t('l_Today')),
              Tab(text: context.t('l_My_dishes')),
              Tab(text: context.t('l_History')),
            ],
          ),
        ),
        body: const TabBarView(
          children: [_TodayTab(), _DishesTab(), _HistoryTab()],
        ),
      ),
    );
  }
}

Future<void> _openDishPicker(BuildContext context, CookMenuDay? menu) =>
    Navigator.of(context).push(
      MaterialPageRoute(
        fullscreenDialog: true,
        builder: (_) => _MenuEditor(menu: menu),
      ),
    );

class _TodayTab extends ConsumerWidget {
  const _TodayTab();

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final menu = ref.watch(cookTodayMenuProvider);
    return AsyncValueView(
      value: menu,
      onRetry: () => ref.invalidate(cookTodayMenuProvider),
      data: (m) {
        if (m == null) {
          return EmptyState(
            icon: Icons.menu_book_outlined,
            title: context.t('l_No_menu_today'),
            subtitle: context.t('l_No_menu_today_hint'),
            actionLabel: context.t('l_Create_menu'),
            onAction: () => _openDishPicker(context, null),
          );
        }
        return RefreshIndicator(
          onRefresh: () => ref.refresh(cookTodayMenuProvider.future),
          child: ListView(
            padding: const EdgeInsets.only(bottom: 100),
            children: [
              Padding(
                padding: const EdgeInsets.fromLTRB(16, 16, 16, 12),
                child: Text(
                  context.t('l_Dishes_in_menu', {'count': m.dishes.length}),
                  style: Theme.of(context).textTheme.titleMedium,
                ),
              ),
              for (final d in m.dishes) CookDishRow(dish: d),
              Padding(
                padding: const EdgeInsets.all(16),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    PrimaryButton(
                      icon: Icons.edit_rounded,
                      label: context.t('l_Edit_menu'),
                      onPressed: () => _openDishPicker(context, m),
                    ),
                    const SizedBox(height: 8),
                    TextButton(
                      style: TextButton.styleFrom(
                        foregroundColor: AppColors.error,
                      ),
                      onPressed: () async {
                        final ok = await showDialog<bool>(
                          context: context,
                          builder: (ctx) => AlertDialog(
                            content: Text(context.t('l_Delete_menu_confirm')),
                            actions: [
                              TextButton(
                                onPressed: () => Navigator.pop(ctx, false),
                                child: Text(context.t('l_Cancel')),
                              ),
                              TextButton(
                                onPressed: () => Navigator.pop(ctx, true),
                                child: Text(context.t('l_Delete')),
                              ),
                            ],
                          ),
                        );
                        if (ok != true) return;
                        try {
                          await ref.read(cookApiProvider).deleteMenu(m.id);
                          ref.invalidate(cookTodayMenuProvider);
                        } on ApiException catch (e) {
                          if (context.mounted) {
                            showAppSnack(context, e.message, error: true);
                          }
                        }
                      },
                      child: Text(context.t('l_Delete_menu')),
                    ),
                  ],
                ),
              ),
            ],
          ),
        );
      },
    );
  }
}

class _DishesTab extends ConsumerWidget {
  const _DishesTab();

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final dishes = ref.watch(cookDishesProvider);
    Future<void> open([Dish? d]) =>
        Navigator.of(context)
            .push(MaterialPageRoute(builder: (_) => DishFormScreen(dish: d)));
    return Scaffold(
      floatingActionButton: FloatingActionButton.extended(
        heroTag: 'new-dish',
        onPressed: () => open(),
        icon: const Icon(Icons.add),
        label: Text(context.t('l_New_dish')),
      ),
      body: AsyncValueView(
        value: dishes,
        onRetry: () => ref.invalidate(cookDishesProvider),
        data: (list) => list.isEmpty
            ? EmptyState(
                icon: Icons.restaurant_outlined,
                title: context.t('l_No_dishes_yet'),
              )
            : RefreshIndicator(
                onRefresh: () => ref.refresh(cookDishesProvider.future),
                child: ListView(
                  padding: const EdgeInsets.fromLTRB(0, 16, 0, 100),
                  children: [
                    for (final d in list)
                      CookDishRow(
                        dish: d,
                        onTap: () => open(d),
                        trailing: IconButton(
                          tooltip: context.t('l_Delete'),
                          icon: const Icon(
                            Icons.delete_outline,
                            color: AppColors.error,
                          ),
                          onPressed: () async {
                            final ok = await showDialog<bool>(
                              context: context,
                              builder: (ctx) => AlertDialog(
                                content: Text(
                                  context.t('l_Delete_confirm', {
                                    'name': d.name,
                                  }),
                                ),
                                actions: [
                                  TextButton(
                                    onPressed: () => Navigator.pop(ctx, false),
                                    child: Text(context.t('l_Cancel')),
                                  ),
                                  TextButton(
                                    onPressed: () => Navigator.pop(ctx, true),
                                    child: Text(context.t('l_Delete')),
                                  ),
                                ],
                              ),
                            );
                            if (ok != true) return;
                            try {
                              await ref.read(cookApiProvider).deleteDish(d.id);
                              ref.invalidate(cookDishesProvider);
                              if (context.mounted) {
                                showAppSnack(context, 'l_Dish_deleted');
                              }
                            } on ApiException catch (e) {
                              if (context.mounted) {
                                showAppSnack(context, e.message, error: true);
                              }
                            }
                          },
                        ),
                      ),
                  ],
                ),
              ),
      ),
    );
  }
}

class _HistoryTab extends ConsumerWidget {
  const _HistoryTab();

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final history = ref.watch(_historyProvider);
    return AsyncValueView(
      value: history,
      onRetry: () => ref.invalidate(_historyProvider),
      data: (list) => list.isEmpty
          ? EmptyState(
              icon: Icons.history_rounded,
              title: context.t('l_No_menu_history'),
            )
          : ListView(
              children: [
                for (final m in list)
                  ExpansionTile(
                    title: Text(
                      m.date,
                      style: const TextStyle(fontWeight: FontWeight.w700),
                    ),
                    subtitle: Text(
                      context.t('l_Dishes_in_menu', {'count': m.dishes.length}),
                    ),
                    children: [for (final d in m.dishes) CookDishRow(dish: d)],
                  ),
              ],
            ),
    );
  }
}

/// Pick which catalog dishes are on today's menu.
class _MenuEditor extends ConsumerStatefulWidget {
  const _MenuEditor({this.menu});
  final CookMenuDay? menu;

  @override
  ConsumerState<_MenuEditor> createState() => _MenuEditorState();
}

class _MenuEditorState extends ConsumerState<_MenuEditor> {
  late final Set<String> _selected = {...?widget.menu?.dishes.map((d) => d.id)};
  String _q = '';
  bool _saving = false;

  Future<void> _save() async {
    if (_selected.isEmpty) {
      showAppSnack(context, 'l_Select_at_least_one_dish', error: true);
      return;
    }
    setState(() => _saving = true);
    try {
      final api = ref.read(cookApiProvider);
      widget.menu == null
          ? await api.createMenu(todayYmd(), _selected.toList())
          : await api.updateMenu(widget.menu!.id, _selected.toList());
      ref.invalidate(cookTodayMenuProvider);
      ref.invalidate(cookStatsProvider);
      if (mounted) Navigator.pop(context);
    } on ApiException catch (e) {
      if (mounted) showAppSnack(context, e.message, error: true);
    } finally {
      if (mounted) setState(() => _saving = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final dishes = ref.watch(cookDishesProvider);
    return Scaffold(
      appBar: AppBar(
        title: Text(
          context.t(widget.menu == null ? 'l_Create_menu' : 'l_Edit_menu'),
        ),
      ),
      body: AsyncValueView(
        value: dishes,
        onRetry: () => ref.invalidate(cookDishesProvider),
        data: (list) {
          if (list.isEmpty) {
            return EmptyState(
              icon: Icons.restaurant_outlined,
              title: context.t('l_No_dishes_yet'),
              actionLabel: context.t('l_New_dish'),
              onAction: () => Navigator.of(
                context,
              ).push(MaterialPageRoute(builder: (_) => const DishFormScreen())),
            );
          }
          final q = _q.toLowerCase();
          final shown = list
              .where((d) => q.isEmpty || d.name.toLowerCase().contains(q))
              .toList();
          return Column(
            children: [
              Padding(
                padding: const EdgeInsets.fromLTRB(16, 4, 16, 8),
                child: TextField(
                  onChanged: (v) => setState(() => _q = v),
                  decoration: InputDecoration(
                    prefixIcon: const Icon(Icons.search_rounded),
                    hintText: context.t('l_Search_dishes'),
                  ),
                ),
              ),
              Expanded(
                child: ListView(
                  children: [
                    for (final d in shown)
                      CheckboxListTile(
                        value: _selected.contains(d.id),
                        onChanged: (v) => setState(
                          () => v == true
                              ? _selected.add(d.id)
                              : _selected.remove(d.id),
                        ),
                        secondary: ClipRRect(
                          borderRadius: BorderRadius.circular(10),
                          child: SizedBox(
                            width: 48,
                            height: 48,
                            child: NetImage(d.imageUrl),
                          ),
                        ),
                        title: Text(
                          d.name,
                          style: const TextStyle(fontWeight: FontWeight.w600),
                        ),
                        subtitle: Text('${d.price.round()} ₸'),
                      ),
                  ],
                ),
              ),
            ],
          );
        },
      ),
      bottomNavigationBar: SafeArea(
        minimum: const EdgeInsets.fromLTRB(16, 8, 16, 12),
        child: PrimaryButton(
          label: '${context.t('l_Save')} · ${_selected.length}',
          loading: _saving,
          onPressed: _save,
        ),
      ),
    );
  }
}

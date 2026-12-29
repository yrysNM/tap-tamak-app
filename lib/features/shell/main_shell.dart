import 'package:go_router/go_router.dart';
import 'package:material_ui/material_ui.dart';

import '../../core/i18n/i18n.dart';
import '../../core/theme/app_colors.dart';

class ShellTab {
  const ShellTab(this.labelKey, this.icon, this.selectedIcon);
  final String labelKey;
  final IconData icon;
  final IconData selectedIcon;
}

const clientTabs = [
  ShellTab('l_Home', Icons.home_outlined, Icons.home_rounded),
  ShellTab('l_Orders', Icons.shopping_bag_outlined, Icons.shopping_bag_rounded),
  ShellTab('l_Map', Icons.map_outlined, Icons.map_rounded),
  ShellTab('l_Profile', Icons.person_outline_rounded, Icons.person_rounded),
];

const cookTabs = [
  ShellTab('l_Dashboard', Icons.dashboard_outlined, Icons.dashboard_rounded),
  ShellTab('l_Orders', Icons.receipt_long_outlined, Icons.receipt_long_rounded),
  ShellTab(
    'l_Menu',
    Icons.restaurant_menu_outlined,
    Icons.restaurant_menu_rounded,
  ),
  ShellTab('l_Profile', Icons.person_outline_rounded, Icons.person_rounded),
];

/// Bottom navigation that keeps each tab's stack alive. Figma style: white
/// bar, grey icons, the active tab in an orange circle with an orange label.
class MainShell extends StatelessWidget {
  const MainShell({super.key, required this.shell, required this.tabs, this.banner});

  final StatefulNavigationShell shell;
  final List<ShellTab> tabs;

  /// Optional strip between the page and the navigation bar.
  final Widget? banner;

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      body: banner == null
          ? shell
          : Column(children: [Expanded(child: shell), banner!]),
      bottomNavigationBar: DecoratedBox(
        decoration: const BoxDecoration(
          color: AppColors.white,
          borderRadius: BorderRadius.vertical(top: Radius.circular(24)),
          boxShadow: AppShadows.floating,
        ),
        child: SafeArea(
          top: false,
          child: SizedBox(
            height: 70,
            child: Row(
              children: [
                for (var i = 0; i < tabs.length; i++)
                  Expanded(
                    child: _NavItem(
                      tab: tabs[i],
                      selected: i == shell.currentIndex,
                      onTap: () => shell.goBranch(
                        i,
                        initialLocation: i == shell.currentIndex,
                      ),
                    ),
                  ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}

class _NavItem extends StatelessWidget {
  const _NavItem({
    required this.tab,
    required this.selected,
    required this.onTap,
  });

  final ShellTab tab;
  final bool selected;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final label = context.t(tab.labelKey);
    return Semantics(
      button: true,
      selected: selected,
      label: label,
      excludeSemantics: true,
      child: InkResponse(
        onTap: onTap,
        radius: 36,
        child: Column(
          mainAxisAlignment: MainAxisAlignment.center,
          children: [
            AnimatedContainer(
              duration: const Duration(milliseconds: 200),
              curve: Curves.easeOut,
              width: 36,
              height: 36,
              decoration: BoxDecoration(
                color: selected ? AppColors.primary : const Color(0x00000000),
                shape: BoxShape.circle,
                boxShadow: selected ? AppShadows.button : null,
              ),
              child: Icon(
                selected ? tab.selectedIcon : tab.icon,
                size: 22,
                color: selected ? AppColors.white : AppColors.subtle,
              ),
            ),
            const SizedBox(height: 3),
            Text(
              label,
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
              style: TextStyle(
                fontSize: 12,
                fontWeight: selected ? FontWeight.w700 : FontWeight.w500,
                color: selected ? AppColors.primaryText : AppColors.subtle,
              ),
            ),
          ],
        ),
      ),
    );
  }
}

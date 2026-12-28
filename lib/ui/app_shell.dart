import 'package:material_ui/material_ui.dart';

import '../core/design/app_palette.dart';
import '../core/design/app_theme.dart';
import '../state/app_scope.dart';
import 'account_page.dart';
import 'catalog_page.dart';
import 'settings_page.dart';

/// Kerangka utama dengan tiga tab bawah: Katalog, Akun, Pengaturan.
class AppShell extends StatelessWidget {
  const AppShell({super.key});

  @override
  Widget build(BuildContext context) {
    final controller = AppScope.of(context);
    final palette = context.palette;
    return Scaffold(
      backgroundColor: palette.background,
      body: SafeArea(
        bottom: false,
        child: IndexedStack(
          index: controller.tabIndex,
          children: const <Widget>[
            CatalogPage(),
            AccountPage(),
            SettingsPage(),
          ],
        ),
      ),
      bottomNavigationBar: _BottomNav(
        index: controller.tabIndex,
        onChanged: controller.setTab,
      ),
    );
  }
}

class _BottomNav extends StatelessWidget {
  const _BottomNav({required this.index, required this.onChanged});

  final int index;
  final ValueChanged<int> onChanged;

  static const List<({IconData active, IconData idle, String label})> _items =
      <({IconData active, IconData idle, String label})>[
        (
          active: Icons.grid_view_rounded,
          idle: Icons.grid_view_outlined,
          label: 'Katalog',
        ),
        (
          active: Icons.person_rounded,
          idle: Icons.person_outline_rounded,
          label: 'Akun',
        ),
        (
          active: Icons.settings_rounded,
          idle: Icons.settings_outlined,
          label: 'Pengaturan',
        ),
      ];

  @override
  Widget build(BuildContext context) {
    final palette = context.palette;
    return Container(
      decoration: BoxDecoration(
        color: palette.surface,
        border: Border(top: BorderSide(color: palette.border, width: 1)),
      ),
      child: SafeArea(
        top: false,
        child: SizedBox(
          height: 58,
          child: Row(
            children: <Widget>[
              for (var i = 0; i < _items.length; i++)
                Expanded(
                  child: _NavItem(
                    key: Key('nav-${_items[i].label.toLowerCase()}'),
                    item: _items[i],
                    selected: index == i,
                    onTap: () => onChanged(i),
                  ),
                ),
            ],
          ),
        ),
      ),
    );
  }
}

class _NavItem extends StatelessWidget {
  const _NavItem({
    super.key,
    required this.item,
    required this.selected,
    required this.onTap,
  });

  final ({IconData active, IconData idle, String label}) item;
  final bool selected;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final palette = context.palette;
    final foreground = selected ? palette.textPrimary : palette.textSecondary;
    return Semantics(
      button: true,
      selected: selected,
      label: item.label,
      child: Material(
        color: Colors.transparent,
        child: InkWell(
          onTap: onTap,
          child: Column(
            mainAxisAlignment: MainAxisAlignment.center,
            children: <Widget>[
              Container(
                width: 22,
                height: 2,
                color: selected ? palette.action : Colors.transparent,
              ),
              const SizedBox(height: 6),
              Icon(
                selected ? item.active : item.idle,
                size: 21,
                color: foreground,
              ),
              const SizedBox(height: 3),
              Text(
                item.label,
                style: TextStyle(
                  fontFamily: AppTheme.uiFont,
                  fontSize: 11.5,
                  fontWeight: selected ? FontWeight.w700 : FontWeight.w500,
                  color: foreground,
                  height: 1.1,
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

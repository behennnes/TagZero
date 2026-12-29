import 'package:material_ui/material_ui.dart';

import '../core/design/app_palette.dart';
import '../core/design/app_theme.dart';
import '../models/app_tab.dart';
import '../state/app_scope.dart';
import 'account_page.dart';
import 'bookmark_page.dart';
import 'catalog_page.dart';
import 'settings_page.dart';

/// Kerangka utama dengan empat tab bawah: Promo, Bookmark, Akun, Pengaturan.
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
            BookmarkPage(),
            AccountPage(),
            SettingsPage(),
          ],
        ),
      ),
      bottomNavigationBar: _BottomNav(
        selected: controller.currentTab,
        onChanged: controller.setTab,
      ),
    );
  }
}

class _BottomNav extends StatelessWidget {
  const _BottomNav({required this.selected, required this.onChanged});

  final AppTab selected;
  final ValueChanged<AppTab> onChanged;

  static const List<
    ({AppTab tab, IconData active, IconData idle, String label, String keyName})
  >
  _items =
      <
        ({
          AppTab tab,
          IconData active,
          IconData idle,
          String label,
          String keyName,
        })
      >[
        (
          tab: AppTab.promo,
          active: Icons.local_offer_rounded,
          idle: Icons.local_offer_outlined,
          label: 'Promo',
          keyName: 'promo',
        ),
        (
          tab: AppTab.bookmark,
          active: Icons.bookmark_rounded,
          idle: Icons.bookmark_border_rounded,
          label: 'Bookmark',
          keyName: 'bookmark',
        ),
        (
          tab: AppTab.account,
          active: Icons.person_rounded,
          idle: Icons.person_outline_rounded,
          label: 'Akun',
          keyName: 'akun',
        ),
        (
          tab: AppTab.settings,
          active: Icons.settings_rounded,
          idle: Icons.settings_outlined,
          label: 'Pengaturan',
          keyName: 'pengaturan',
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
                    key: Key('nav-${_items[i].keyName}'),
                    item: _items[i],
                    selected: selected == _items[i].tab,
                    onTap: () => onChanged(_items[i].tab),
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

  final ({
    AppTab tab,
    IconData active,
    IconData idle,
    String label,
    String keyName,
  })
  item;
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
              Padding(
                padding: const EdgeInsets.symmetric(horizontal: 3),
                child: FittedBox(
                  fit: BoxFit.scaleDown,
                  child: Text(
                    item.label,
                    maxLines: 1,
                    softWrap: false,
                    style: TextStyle(
                      fontFamily: AppTheme.uiFont,
                      fontSize: 11.5,
                      fontWeight: selected ? FontWeight.w700 : FontWeight.w500,
                      color: foreground,
                      height: 1.1,
                    ),
                  ),
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

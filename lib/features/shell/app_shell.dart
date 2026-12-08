import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../core/theme/app_colors.dart';
import '../../core/theme/app_theme.dart';
import '../../core/theme/app_typography.dart';
import '../calendar/calendar_screen.dart';
import '../checkout/checkout_screen.dart';
import '../clients/clients_screen.dart';
import '../clients/clients_store.dart';
import '../home/home_screen.dart';
import 'app_menu_drawer.dart';
import 'nav_config.dart';
import 'navigation.dart';
import 'shell_store.dart';
import '../../core/widgets/status_bar.dart';

/// Root layout: tab pages, bottom navigation and the menu drawer.
class AppShell extends ConsumerWidget {
  const AppShell({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final tab = ref.watch(shellStore.select((s) => s.tabIndex));
    final visit = ref.watch(shellStore.select((s) => s.visit));

    // White icons over the dark bottom nav; the drawer overrides the top.
    // Back on a tab's first screen asks for a second press before leaving
    // (open sheets, pushed pages and the drawer close first as usual).
    return PopScope(
      canPop: false,
      onPopInvokedWithResult: (didPop, _) {
        if (didPop) return;
        // The side menu is open: back just closes it.
        final scaffold = shellScaffoldKey.currentState;
        if (scaffold?.isDrawerOpen ?? false) {
          scaffold!.closeDrawer();
          return;
        }
        final clients = ref.read(clientsStore);
        if (tab == 2 && clients.selecting) {
          ref.read(clientsStore.notifier).clearSelection();
          return;
        }
        if (ref.read(shellStore.notifier).confirmExit()) {
          SystemNavigator.pop();
          return;
        }
        ScaffoldMessenger.of(context)
          ..hideCurrentSnackBar()
          ..showSnackBar(
            const SnackBar(
              content: Text('Tap Back Again To Exit'),
              duration: Duration(seconds: 2),
            ),
          );
      },
      child: StatusBarStyle(
        lightNav: true,
        child: Scaffold(
          key: shellScaffoldKey,
          backgroundColor: AppColors.white,
          drawer: const AppMenuDrawer(),
          drawerScrimColor: AppColors.sidebar.withValues(alpha: 0.55),
          body: IndexedStack(
            index: tab,
            children: [
              for (final (i, page) in const [
                HomeScreen(),
                CalendarScreen(),
                ClientsScreen(),
                CheckoutScreen(),
              ].indexed)
                _TabPage(active: i == tab, visit: visit, child: page),
            ],
          ),
          bottomNavigationBar: AppBottomNav(
            index: tab,
            onTap: (i) {
              if (bottomTabs[i].destination == null) {
                openMenu();
              } else {
                ref.read(shellStore.notifier)
                  ..selectTab(i)
                  ..collapseGroups();
              }
            },
          ),
        ),
      ),
    );
  }
}

/// A bottom tab's page. Tabs stay alive in the [IndexedStack], so their
/// lists would reopen where they were left: this scrolls a page back to
/// the top when it's left (hidden, so no jump shows) and when its tab is
/// tapped again while open.
class _TabPage extends StatefulWidget {
  const _TabPage({
    required this.active,
    required this.visit,
    required this.child,
  });

  final bool active;
  final int visit;
  final Widget child;

  @override
  State<_TabPage> createState() => _TabPageState();
}

class _TabPageState extends State<_TabPage> {
  @override
  void didUpdateWidget(_TabPage old) {
    super.didUpdateWidget(old);
    final left = old.active && !widget.active;
    final tappedAgain =
        old.active && widget.active && old.visit != widget.visit;
    if (left || tappedAgain) {
      WidgetsBinding.instance.addPostFrameCallback((_) {
        if (mounted) scrollToTop(context);
      });
    }
  }

  @override
  Widget build(BuildContext context) => widget.child;
}

/// Puts every vertical list under [context] back where it opens: the top,
/// or the controller's own starting offset (the calendar's current hour).
void scrollToTop(BuildContext context) {
  void visit(Element e) {
    if (e is StatefulElement && e.state is ScrollableState) {
      final state = e.state as ScrollableState;
      final p = state.position;
      if (p.axis == Axis.vertical && p.hasPixels && p.hasContentDimensions) {
        final home = (state.widget.controller?.initialScrollOffset ?? 0)
            .clamp(p.minScrollExtent, p.maxScrollExtent)
            .toDouble();
        if (p.pixels != home) p.jumpTo(home);
      }
    }
    e.visitChildElements(visit);
  }

  context.visitChildElements(visit);
}

/// Flat full-width bottom bar in the desktop sidebar's colours (#020A52
/// navy, #3244F9 active tile with a glow).
class AppBottomNav extends StatelessWidget {
  const AppBottomNav({super.key, required this.index, required this.onTap});

  final int index;
  final ValueChanged<int> onTap;

  @override
  Widget build(BuildContext context) {
    final bottom = MediaQuery.paddingOf(context).bottom;
    return DecoratedBox(
      decoration: BoxDecoration(
        gradient: const LinearGradient(
          begin: Alignment.topLeft,
          end: Alignment.bottomRight,
          colors: [AppColors.darkBlue, AppColors.sidebar],
        ),
        border: Border(
          top: BorderSide(color: Colors.white.withValues(alpha: 0.08)),
        ),
        boxShadow: [
          BoxShadow(
            color: AppColors.sidebar.withValues(alpha: 0.25),
            blurRadius: 16,
            offset: const Offset(0, -4),
          ),
        ],
      ),
      child: Stack(
        children: [
          // Brand glow from the top-left corner, as in the menu.
          const Positioned.fill(
            child: DecoratedBox(
              decoration: BoxDecoration(
                gradient: RadialGradient(
                  center: Alignment(-1, -1.2),
                  radius: 1.6,
                  colors: [Color(0x593244F9), Color(0x003244F9)],
                ),
              ),
            ),
          ),
          Padding(
            padding: EdgeInsets.only(bottom: bottom),
            child: SizedBox(
              height: AppSize.bottomNav + 6,
              child: Row(
                children: [
                  for (var i = 0; i < bottomTabs.length; i++)
                    Expanded(
                      child: _NavButton(
                        tab: bottomTabs[i],
                        active: i == index,
                        onTap: () => onTap(i),
                      ),
                    ),
                ],
              ),
            ),
          ),
        ],
      ),
    );
  }
}

class _NavButton extends StatelessWidget {
  const _NavButton({
    required this.tab,
    required this.active,
    required this.onTap,
  });

  final BottomTab tab;
  final bool active;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final fg = active ? Colors.white : Colors.white.withValues(alpha: 0.62);
    return Semantics(
      button: true,
      selected: active,
      label: tab.label,
      child: InkResponse(
        onTap: onTap,
        radius: 36,
        highlightColor: Colors.white10,
        splashColor: Colors.white10,
        child: Column(
          mainAxisAlignment: MainAxisAlignment.center,
          children: [
            AnimatedContainer(
              duration: const Duration(milliseconds: 220),
              curve: Curves.easeOutCubic,
              width: active ? 46 : 36,
              height: 32,
              decoration: BoxDecoration(
                color: active
                    ? AppColors.primary
                    : Colors.white.withValues(alpha: 0.06),
                borderRadius: BorderRadius.circular(11),
                boxShadow: active
                    ? [
                        BoxShadow(
                          color: AppColors.primary.withValues(alpha: 0.6),
                          blurRadius: 14,
                          spreadRadius: -2,
                          offset: const Offset(0, 4),
                        ),
                      ]
                    : null,
              ),
              child: Icon(tab.icon, size: 18, color: fg),
            ),
            const SizedBox(height: 5),
            Text(
              tab.label,
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
              style: AppText.xs.copyWith(
                fontSize: 11,
                height: 1.1,
                color: fg,
                fontWeight: active ? FontWeight.w700 : FontWeight.w500,
              ),
            ),
          ],
        ),
      ),
    );
  }
}

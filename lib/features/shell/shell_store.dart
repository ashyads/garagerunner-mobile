import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../auth/auth_store.dart';
import 'nav_config.dart';

/// App-wide navigation state (the Flutter counterpart of a Zustand store).
class ShellState {
  const ShellState({
    this.tabIndex = 0,
    this.visit = 0,
    this.expanded = const {},
  });

  /// Selected bottom tab (0..3; the Menu tab never becomes selected).
  final int tabIndex;

  /// Bumped on every tab selection, the current tab included, so a page
  /// can go back to its top each time it's opened.
  final int visit;

  /// Sidebar groups that are open in the menu.
  final Set<String> expanded;

  AppDestination get activeDestination => bottomTabs[tabIndex].destination!;

  ShellState copyWith({int? tabIndex, int? visit, Set<String>? expanded}) =>
      ShellState(
        tabIndex: tabIndex ?? this.tabIndex,
        visit: visit ?? this.visit,
        expanded: expanded ?? this.expanded,
      );
}

class ShellStore extends Notifier<ShellState> {
  @override
  ShellState build() {
    // Signing out (or in) starts over on the first tab, so the next login
    // doesn't land where the last session left off.
    ref.watch(authStore.select((s) => s.user == null));
    return const ShellState();
  }

  void selectTab(int index) =>
      state = state.copyWith(tabIndex: index, visit: state.visit + 1);

  DateTime? _lastBack;

  /// Back pressed on a tab's first screen: true when it is the second
  /// press within [window] (leave the app), false for the first one (show
  /// "Tap Back Again To Exit").
  bool confirmExit({Duration window = const Duration(seconds: 2)}) {
    final now = DateTime.now();
    final last = _lastBack;
    if (last != null && now.difference(last) <= window) {
      _lastBack = null;
      return true;
    }
    _lastBack = now;
    return false;
  }

  /// Index of the bottom tab that shows [d], or -1 if it is not a tab.
  int tabFor(AppDestination d) =>
      bottomTabs.indexWhere((t) => t.destination == d);

  /// Opens [title]'s group and closes any other (one open at a time), or
  /// closes it if it was already open.
  void toggleGroup(String title) {
    state = state.copyWith(
      expanded: state.expanded.contains(title) ? const {} : {title},
    );
  }

  /// Folds every menu group (after navigating, so the menu reopens tidy).
  void collapseGroups() {
    if (state.expanded.isNotEmpty) {
      state = state.copyWith(expanded: const {});
    }
  }
}

final shellStore = NotifierProvider<ShellStore, ShellState>(ShellStore.new);

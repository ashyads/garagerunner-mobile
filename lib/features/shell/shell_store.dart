import 'package:flutter_riverpod/flutter_riverpod.dart';

import 'nav_config.dart';

/// App-wide navigation state (the Flutter counterpart of a Zustand store).
class ShellState {
  const ShellState({this.tabIndex = 0, this.expanded = const {}});

  /// Selected bottom tab (0..3; the Menu tab never becomes selected).
  final int tabIndex;

  /// Sidebar groups that are open in the menu.
  final Set<String> expanded;

  AppDestination get activeDestination => bottomTabs[tabIndex].destination!;

  ShellState copyWith({int? tabIndex, Set<String>? expanded}) => ShellState(
    tabIndex: tabIndex ?? this.tabIndex,
    expanded: expanded ?? this.expanded,
  );
}

class ShellStore extends Notifier<ShellState> {
  @override
  ShellState build() => const ShellState();

  void selectTab(int index) => state = state.copyWith(tabIndex: index);

  DateTime? _lastBack;

  /// Back pressed on a tab's first screen: true when it is the second
  /// press within [window] (leave the app), false for the first one (show
  /// "Press back again to exit").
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

  void toggleGroup(String title) {
    final next = {...state.expanded};
    next.contains(title) ? next.remove(title) : next.add(title);
    state = state.copyWith(expanded: next);
  }
}

final shellStore = NotifierProvider<ShellStore, ShellState>(ShellStore.new);

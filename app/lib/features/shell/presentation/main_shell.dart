import 'package:flutter/material.dart';
import 'package:go_router/go_router.dart';

import 'mini_player.dart';

/// Bottom navigation shell: five main tabs plus Settings.
class MainShell extends StatelessWidget {
  const MainShell({super.key, required this.navigationShell});

  final StatefulNavigationShell navigationShell;

  static const destinations = [
    NavigationDestination(icon: Icon(Icons.home_outlined), selectedIcon: Icon(Icons.home), label: 'Home'),
    NavigationDestination(
        icon: Icon(Icons.groups_outlined), selectedIcon: Icon(Icons.groups), label: 'Community'),
    NavigationDestination(
        icon: Icon(Icons.school_outlined), selectedIcon: Icon(Icons.school), label: 'Courses'),
    NavigationDestination(
        icon: Icon(Icons.chat_bubble_outline), selectedIcon: Icon(Icons.chat_bubble), label: 'Messages'),
    NavigationDestination(
        icon: Icon(Icons.event_outlined), selectedIcon: Icon(Icons.event), label: 'Workshops'),
    NavigationDestination(
        icon: Icon(Icons.settings_outlined), selectedIcon: Icon(Icons.settings), label: 'Settings'),
  ];

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      body: navigationShell,
      bottomNavigationBar: Column(mainAxisSize: MainAxisSize.min, children: [
        const MiniPlayer(),
        NavigationBar(
          key: const Key('bottomNav'),
          labelTextStyle: const WidgetStatePropertyAll(TextStyle(fontSize: 11, overflow: TextOverflow.ellipsis)),
          selectedIndex: navigationShell.currentIndex,
          destinations: destinations,
          onDestinationSelected: (i) => navigationShell.goBranch(
            i,
            initialLocation: i == navigationShell.currentIndex,
          ),
        ),
      ]),
    );
  }
}

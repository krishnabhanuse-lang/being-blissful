import 'package:flutter/material.dart';

import '../../../core/widgets/empty_state.dart';
import 'profile_action.dart';

/// Temporary tab body. Each tab is replaced by its real feature screen
/// in the phase that builds it (Home: 4, Courses: 5, Community: 7, ...).
class TabPlaceholder extends StatelessWidget {
  const TabPlaceholder({super.key, required this.title, required this.icon});

  final String title;
  final IconData icon;

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(title: Text(title), actions: const [ProfileAction()]),
      body: EmptyState(icon: icon, title: title, message: 'Coming in the next build.'),
    );
  }
}

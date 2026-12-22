import 'package:material_ui/material_ui.dart';

import '../../app_scope.dart';
import '../../core/l10n/language_scope.dart';
import '../assessment/which_wound_screen.dart';
import '../home/home_screen.dart';
import '../profile/profile_screen.dart';

/// The main app after a patient's records are open:
/// bottom navigation with Home, Camera and Profile.
class AppShell extends StatefulWidget {
  const AppShell({super.key});

  @override
  State<AppShell> createState() => _AppShellState();
}

class _AppShellState extends State<AppShell> {
  int _index = 0;
  bool _cameraStartsWithNewWound = false;

  void _goTo(int index, {bool newWound = false}) {
    context.services.voice.stop(); // leaving a tab ends its speech
    setState(() {
      _index = index;
      _cameraStartsWithNewWound = newWound;
    });
  }

  /// After a wound check: close the check pages and show Home.
  void _finishCheck() {
    Navigator.of(context).popUntil((route) => route.isFirst);
    _goTo(0);
  }

  @override
  Widget build(BuildContext context) {
    final s = context.strings;
    // Only the visible tab is built, so the camera (inside the Camera tab's
    // pages) is never running in the background.
    final Widget page = switch (_index) {
      0 => HomeScreen(
        onCheckWound: () => _goTo(1),
        onAddWound: () => _goTo(1, newWound: true),
        onFinishCheck: _finishCheck,
      ),
      1 => WhichWoundScreen(
        key: ValueKey(_cameraStartsWithNewWound),
        onFinished: _finishCheck,
        startWithNewWound: _cameraStartsWithNewWound,
      ),
      _ => const ProfileScreen(),
    };
    return Scaffold(
      body: SafeArea(child: page),
      bottomNavigationBar: NavigationBar(
        selectedIndex: _index,
        onDestinationSelected: _goTo,
        destinations: [
          NavigationDestination(
            icon: const Icon(Icons.home_outlined),
            selectedIcon: const Icon(Icons.home_rounded),
            label: s.navHome,
          ),
          NavigationDestination(
            icon: const Icon(Icons.camera_alt_outlined),
            selectedIcon: const Icon(Icons.camera_alt_rounded),
            label: s.navCamera,
          ),
          NavigationDestination(
            icon: const Icon(Icons.person_outline_rounded),
            selectedIcon: const Icon(Icons.person_rounded),
            label: s.navProfile,
          ),
        ],
      ),
    );
  }
}

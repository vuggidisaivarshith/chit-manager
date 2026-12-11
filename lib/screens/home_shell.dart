import 'package:flutter/material.dart';
import '../features/auctions/auctions_screen.dart';
import '../features/cashbook/cashbook_screen.dart';
import '../features/settings/settings_screen.dart';
import '../l10n/app_strings.dart';
import 'collect_screen.dart';
import 'dashboard_screen.dart';
import 'groups_screen.dart';
import 'members_screen.dart';

class HomeShell extends StatefulWidget {
  final bool isTelugu;
  final bool isDarkMode;
  final VoidCallback onToggleLanguage;
  final VoidCallback onToggleTheme;

  const HomeShell({
    super.key,
    required this.isTelugu,
    required this.isDarkMode,
    required this.onToggleLanguage,
    required this.onToggleTheme,
  });

  @override
  State<HomeShell> createState() => _HomeShellState();
}

class _HomeShellState extends State<HomeShell> {
  int _index = 0;

  @override
  Widget build(BuildContext context) {
    final isTelugu = widget.isTelugu;
    final screens = [
      DashboardScreen(
        isTelugu: isTelugu,
        onGoToCollect: () => setState(() => _index = 3),
        onGoToMembers: () => setState(() => _index = 2),
        onGoToGroups: () => setState(() => _index = 1),
      ),
      GroupsScreen(isTelugu: isTelugu),
      MembersScreen(isTelugu: isTelugu),
      CollectScreen(isTelugu: isTelugu),
      AuctionsScreen(isTelugu: isTelugu),
      CashbookScreen(isTelugu: isTelugu),
    ];

    return Scaffold(
      appBar: AppBar(
        title: Text(AppStrings.t('app_title', isTelugu)),
        actions: [
          TextButton(
            onPressed: widget.onToggleLanguage,
            child: Text(
              isTelugu ? 'EN' : 'తెలుగు',
              style: const TextStyle(fontWeight: FontWeight.w700),
            ),
          ),
          IconButton(
            onPressed: widget.onToggleTheme,
            icon: Icon(
              widget.isDarkMode ? Icons.light_mode : Icons.dark_mode,
            ),
            tooltip: widget.isDarkMode ? 'Light Mode' : 'Pure Black Dark Mode',
          ),
          IconButton(
            onPressed: () => Navigator.push(
              context,
              MaterialPageRoute(builder: (_) => const SettingsScreen()),
            ),
            icon: const Icon(Icons.settings_outlined),
            tooltip: isTelugu ? 'సెట్టింగులు' : 'Settings',
          ),
        ],
      ),
      body: screens[_index],
      bottomNavigationBar: BottomNavigationBar(
        currentIndex: _index,
        type: BottomNavigationBarType.fixed,
        onTap: (i) => setState(() => _index = i),
        items: [
          BottomNavigationBarItem(
            icon: const Icon(Icons.dashboard_outlined),
            label: AppStrings.t('nav_dashboard', isTelugu),
          ),
          BottomNavigationBarItem(
            icon: const Icon(Icons.layers_outlined),
            label: AppStrings.t('nav_groups', isTelugu),
          ),
          BottomNavigationBarItem(
            icon: const Icon(Icons.people_outline),
            label: AppStrings.t('nav_members', isTelugu),
          ),
          BottomNavigationBarItem(
            icon: const Icon(Icons.add_card),
            label: AppStrings.t('nav_collect', isTelugu),
          ),
          BottomNavigationBarItem(
            icon: const Icon(Icons.gavel_outlined),
            label: isTelugu ? 'వేలం' : 'Auctions',
          ),
          BottomNavigationBarItem(
            icon: const Icon(Icons.account_balance_wallet_outlined),
            label: isTelugu ? 'ఖాతా' : 'Cashbook',
          ),
        ],
      ),
    );
  }
}

import 'dart:ui';

import 'package:cupertino_ui/cupertino_ui.dart';
import 'package:material_ui/material_ui.dart';

import '../theme.dart';
import '../widgets/pressable.dart';
import 'history/history_screen.dart';
import 'scanner/scanner_screen.dart';

class HomeShell extends StatefulWidget {
  const HomeShell({super.key});

  @override
  State<HomeShell> createState() => _HomeShellState();
}

class _HomeShellState extends State<HomeShell> {
  int _selectedIndex = 0;

  void _selectTab(int index) => setState(() => _selectedIndex = index);

  @override
  Widget build(BuildContext context) {
    const tabs = [ScannerScreen(), HistoryScreen()];

    return Scaffold(
      extendBody: true,
      body: IndexedStack(
        index: _selectedIndex,
        children: [
          for (var i = 0; i < tabs.length; i++)
            TickerMode(enabled: i == _selectedIndex, child: tabs[i]),
        ],
      ),
      bottomNavigationBar: _GlassTabBar(
        selectedIndex: _selectedIndex,
        onSelect: _selectTab,
      ),
    );
  }
}

class _GlassTabBar extends StatelessWidget {
  const _GlassTabBar({required this.selectedIndex, required this.onSelect});

  static const _items = [
    (
      icon: CupertinoIcons.qrcode_viewfinder,
      selectedIcon: CupertinoIcons.qrcode_viewfinder,
      label: 'Сканер',
    ),
    (
      icon: CupertinoIcons.clock,
      selectedIcon: CupertinoIcons.clock_fill,
      label: 'История',
    ),
  ];

  final int selectedIndex;
  final ValueChanged<int> onSelect;

  @override
  Widget build(BuildContext context) {
    const radius = BorderRadius.all(Radius.circular(30));
    final colors = Theme.of(context).colorScheme;
    final labelStyle = Theme.of(context).textTheme.labelSmall;

    return SafeArea(
      top: false,
      minimum: const EdgeInsets.only(bottom: 8),
      child: Padding(
        padding: const EdgeInsets.symmetric(horizontal: 16),
        child: DecoratedBox(
          decoration: const BoxDecoration(
            borderRadius: radius,
            boxShadow: AppShadows.raised,
          ),
          child: ClipRRect(
            borderRadius: radius,
            child: BackdropFilter(
              filter: ImageFilter.blur(sigmaX: 20, sigmaY: 20),
              child: DecoratedBox(
                decoration: BoxDecoration(
                  color: colors.surface.withValues(alpha: 0.72),
                  borderRadius: radius,
                  border: Border.all(
                    color: colors.onSurface.withValues(alpha: 0.06),
                    width: 0.5,
                  ),
                ),
                child: Padding(
                  padding: const EdgeInsets.all(6),
                  child: Row(
                    children: _items.indexed.map((entry) {
                      final (index, item) = entry;
                      final isSelected = index == selectedIndex;
                      final color = isSelected
                          ? colors.onSurface
                          : colors.onSurfaceVariant;
                      return Expanded(
                        child: Pressable(
                          onTap: () => onSelect(index),
                          child: AnimatedContainer(
                            duration: const Duration(milliseconds: 220),
                            curve: Curves.easeOutCubic,
                            height: 52,
                            decoration: BoxDecoration(
                              color: isSelected
                                  ? colors.onSurface.withValues(alpha: 0.08)
                                  : Colors.transparent,
                              borderRadius: BorderRadius.circular(24),
                            ),
                            child: Column(
                              mainAxisAlignment: MainAxisAlignment.center,
                              children: [
                                Icon(
                                  isSelected ? item.selectedIcon : item.icon,
                                  size: 22,
                                  color: color,
                                ),
                                const SizedBox(height: 3),
                                Text(
                                  item.label,
                                  style: labelStyle?.copyWith(color: color),
                                ),
                              ],
                            ),
                          ),
                        ),
                      );
                    }).toList(),
                  ),
                ),
              ),
            ),
          ),
        ),
      ),
    );
  }
}

import 'dart:ui';

import 'package:flutter/material.dart';
import 'package:go_router/go_router.dart';

import '../../core/theme/text_styles.dart';
import '../../core/theme/voltra_colors.dart';
import '../../core/utils/responsive.dart';
import 'glass_background.dart';

class _Dest {
  const _Dest(this.label, this.icon, this.selectedIcon);
  final String label;
  final IconData icon;
  final IconData selectedIcon;
}

const _dests = [
  _Dest('Home', Icons.dashboard_outlined, Icons.dashboard_rounded),
  _Dest('Trip', Icons.route_outlined, Icons.route_rounded),
  _Dest('History', Icons.history_rounded, Icons.history_rounded),
  _Dest('Settings', Icons.settings_outlined, Icons.settings_rounded),
];

/// Adaptive navigation shell:
/// - Mobile (< 720): floating glassmorphic + neumorphic bottom pill dock
/// - Tablet / Desktop (720–1439): frosted glass side NavigationRail
/// - Large Desktop / 4K (>= 1440): extended glassmorphic sidebar
class MainShell extends StatelessWidget {
  const MainShell({super.key, required this.shell});
  final StatefulNavigationShell shell;

  void _go(int i) => shell.goBranch(i, initialLocation: i == shell.currentIndex);

  @override
  Widget build(BuildContext context) {
    final c = context.vc;
    final r = context.r;
    final light = Theme.of(context).brightness == Brightness.light;

    if (r.useRail) {
      final extended = r.useExtendedRail;
      return Scaffold(
        backgroundColor: Colors.transparent,
        body: GlassBackground(
          child: Row(children: [
            SafeArea(
              right: false,
              child: ClipRect(
                child: BackdropFilter(
                  filter: ImageFilter.blur(sigmaX: 18, sigmaY: 18),
                  child: Container(
                    decoration: BoxDecoration(
                      color: c.glassFill,
                      border: Border(right: BorderSide(color: c.glassBorder)),
                    ),
                    child: NavigationRail(
                      backgroundColor: Colors.transparent,
                      extended: extended,
                      minExtendedWidth: 215,
                      minWidth: 82,
                      selectedIndex: shell.currentIndex,
                      onDestinationSelected: _go,
                      labelType: extended ? NavigationRailLabelType.none : NavigationRailLabelType.all,
                      indicatorColor: VoltraColors.accent.withOpacity(0.18),
                      selectedIconTheme: const IconThemeData(color: VoltraColors.accent),
                      unselectedIconTheme: IconThemeData(color: c.textSecondary),
                      selectedLabelTextStyle: captionStyle(VoltraColors.accent, size: 13, weight: FontWeight.w700),
                      unselectedLabelTextStyle: captionStyle(c.textSecondary, size: 13),
                      leading: extended
                          ? Padding(
                              padding: const EdgeInsets.fromLTRB(16, 18, 16, 22),
                              child: Row(children: [
                                Image.asset(
                                  'assets/images/logo.png',
                                  width: 28,
                                  height: 28,
                                  errorBuilder: (_, __, ___) =>
                                      const Icon(Icons.bolt_rounded, color: VoltraColors.accent, size: 28),
                                ),
                                const SizedBox(width: 10),
                                Text('VOLTRA',
                                    style: captionStyle(c.text,
                                        size: 18, weight: FontWeight.w800, letterSpacing: 2.5)),
                              ]),
                            )
                          : const SizedBox(height: 12),
                      destinations: [
                        for (final d in _dests)
                          NavigationRailDestination(
                            icon: Icon(d.icon),
                            selectedIcon: Icon(d.selectedIcon),
                            label: Text(d.label),
                          ),
                      ],
                    ),
                  ),
                ),
              ),
            ),
            Expanded(child: shell),
          ]),
        ),
      );
    }

    // Mobile (< 720): floating glass-neumorphic pill dock
    return Scaffold(
      backgroundColor: Colors.transparent,
      body: GlassBackground(
        child: Column(
          children: [
            Expanded(child: shell),
            SafeArea(
              top: false,
              child: Padding(
                padding: const EdgeInsets.fromLTRB(16, 0, 16, 12),
                child: Container(
                  decoration: BoxDecoration(
                    borderRadius: BorderRadius.circular(26),
                    boxShadow: [
                      BoxShadow(
                        color: c.neuLight.withOpacity(light ? 0.85 : 0.42),
                        blurRadius: 14,
                        offset: const Offset(-4, -4),
                      ),
                      BoxShadow(
                        color: c.neuDark.withOpacity(light ? 0.55 : 0.75),
                        blurRadius: 18,
                        offset: const Offset(5, 7),
                      ),
                    ],
                  ),
                  child: ClipRRect(
                    borderRadius: BorderRadius.circular(26),
                    child: BackdropFilter(
                      filter: ImageFilter.blur(sigmaX: 16, sigmaY: 16),
                      child: Container(
                        height: 66,
                        padding: const EdgeInsets.symmetric(horizontal: 6),
                        decoration: BoxDecoration(
                          color: c.glassFill,
                          borderRadius: BorderRadius.circular(26),
                          border: Border.all(color: c.glassBorder, width: 1.1),
                        ),
                        child: Row(
                          mainAxisAlignment: MainAxisAlignment.spaceAround,
                          children: [
                            for (var i = 0; i < _dests.length; i++)
                              _DockItem(
                                dest: _dests[i],
                                selected: shell.currentIndex == i,
                                onTap: () => _go(i),
                              ),
                          ],
                        ),
                      ),
                    ),
                  ),
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }
}

class _DockItem extends StatelessWidget {
  const _DockItem({
    required this.dest,
    required this.selected,
    required this.onTap,
  });

  final _Dest dest;
  final bool selected;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final c = context.vc;
    final light = Theme.of(context).brightness == Brightness.light;
    final color = selected ? VoltraColors.accent : c.textSecondary;
    return Expanded(
      child: InkWell(
        onTap: onTap,
        borderRadius: BorderRadius.circular(20),
        child: AnimatedContainer(
          duration: const Duration(milliseconds: 220),
          margin: const EdgeInsets.symmetric(horizontal: 3, vertical: 6),
          decoration: BoxDecoration(
            color: selected ? c.card : Colors.transparent,
            borderRadius: BorderRadius.circular(20),
            boxShadow: selected
                ? [
                    BoxShadow(
                      color: c.neuLight.withOpacity(light ? 0.85 : 0.35),
                      blurRadius: 8,
                      offset: const Offset(-2, -2),
                    ),
                    BoxShadow(
                      color: c.neuDark.withOpacity(light ? 0.45 : 0.65),
                      blurRadius: 8,
                      offset: const Offset(2, 3),
                    ),
                  ]
                : null,
          ),
          child: Column(
            mainAxisAlignment: MainAxisAlignment.center,
            children: [
              Icon(selected ? dest.selectedIcon : dest.icon, size: 21, color: color),
              const SizedBox(height: 2),
              Text(
                dest.label,
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style: captionStyle(color, size: 11, weight: selected ? FontWeight.w700 : FontWeight.w500),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:suvamove/core/services/haptics.dart';
import 'package:suvamove/core/theme/suva_theme.dart';
import 'package:suvamove/core/theme/suva_tokens.dart';
import 'package:suvamove/core/widgets/offline_banner.dart';
import 'package:suvamove/core/widgets/suva_sync_chip.dart';
import 'package:suvamove/data/sync/sync_models.dart';
import 'package:suvamove/providers/sync_providers.dart';

/// Main navigation shell with AppBar, [SuvaSyncChip], [OfflineBanner],
/// 4-tab bottom bar with animated indicator, fade-through tab transitions,
/// and centre 64dp coral Quick Reset FAB.
class HomeShell extends ConsumerWidget {
  /// Creates a [HomeShell] wrapping [navigationShell].
  const HomeShell({required this.navigationShell, super.key});

  /// The [StatefulNavigationShell] managing the four main branches.
  final StatefulNavigationShell navigationShell;

  static const List<String> _titles = [
    'Body Map',
    'Routines',
    'Breaks',
    'Insights',
  ];

  void _onDestinationSelected(int index) {
    AppHaptics.selection();
    navigationShell.goBranch(
      index,
      initialLocation: index == navigationShell.currentIndex,
    );
  }

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final theme = Theme.of(context);
    final tokens = SuvaTokens.of(context);
    final syncStatus =
        ref.watch(syncStatusProvider).asData?.value ?? const SyncStatus.synced(null);
    final pendingCount = ref.watch(pendingCountProvider).asData?.value ?? 0;
    final currentIndex = navigationShell.currentIndex;

    return Scaffold(
      appBar: AppBar(
        title: Text(_titles[currentIndex]),
        actions: [
          SuvaSyncChip(
            status: syncStatus,
            onTap: () => ref.read(syncServiceProvider).syncNow(manual: true),
          ),
          SizedBox(width: tokens.spaceXs),
          Semantics(
            label: 'Profile',
            button: true,
            child: IconButton(
              constraints: BoxConstraints(
                minWidth: tokens.minTouchTarget,
                minHeight: tokens.minTouchTarget,
              ),
              tooltip: 'Profile',
              onPressed: () => context.push('/profile'),
              icon: CircleAvatar(
                radius: 16,
                backgroundColor: theme.colorScheme.secondaryContainer,
                child: Icon(
                  Icons.person_outline,
                  size: 18,
                  color: theme.colorScheme.onSecondaryContainer,
                ),
              ),
            ),
          ),
          SizedBox(width: tokens.spaceSm),
        ],
      ),
      body: Column(
        children: [
          OfflineBanner(status: syncStatus, pendingCount: pendingCount),
          Expanded(
            child: _FadeThroughBranchView(
              currentIndex: currentIndex,
              child: navigationShell,
            ),
          ),
        ],
      ),
      floatingActionButtonLocation: FloatingActionButtonLocation.centerDocked,
      floatingActionButton: Semantics(
        label: 'Quick Reset',
        button: true,
        child: SizedBox(
          width: 64,
          height: 64,
          child: FloatingActionButton(
            onPressed: () => context.push('/session/quick-reset'),
            backgroundColor: SuvaTheme.coral,
            foregroundColor: Colors.white,
            shape: const CircleBorder(),
            tooltip: 'Quick Reset',
            child: const Padding(
              padding: EdgeInsets.all(6),
              child: FittedBox(
                fit: BoxFit.scaleDown,
                child: Column(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    Icon(Icons.bolt, size: 22),
                    Text(
                      'Quick\nReset',
                      textAlign: TextAlign.center,
                      style: TextStyle(
                        fontSize: 9,
                        fontWeight: FontWeight.w800,
                        height: 1.05,
                      ),
                    ),
                  ],
                ),
              ),
            ),
          ),
        ),
      ),
      bottomNavigationBar: BottomAppBar(
        shape: const CircularNotchedRectangle(),
        notchMargin: 6,
        padding: EdgeInsets.zero,
        height: 68,
        child: Row(
          children: [
            _NavTabItem(
              icon: Icons.accessibility_new,
              label: 'Body',
              selected: currentIndex == 0,
              onTap: () => _onDestinationSelected(0),
            ),
            _NavTabItem(
              icon: Icons.self_improvement,
              label: 'Routines',
              selected: currentIndex == 1,
              onTap: () => _onDestinationSelected(1),
            ),
            const SizedBox(width: 72),
            _NavTabItem(
              icon: Icons.notifications_active,
              label: 'Breaks',
              selected: currentIndex == 2,
              onTap: () => _onDestinationSelected(2),
            ),
            _NavTabItem(
              icon: Icons.show_chart,
              label: 'Insights',
              selected: currentIndex == 3,
              onTap: () => _onDestinationSelected(3),
            ),
          ],
        ),
      ),
    );
  }
}

class _FadeThroughBranchView extends StatefulWidget {
  const _FadeThroughBranchView({
    required this.currentIndex,
    required this.child,
  });

  final int currentIndex;
  final Widget child;

  @override
  State<_FadeThroughBranchView> createState() => _FadeThroughBranchViewState();
}

class _FadeThroughBranchViewState extends State<_FadeThroughBranchView>
    with SingleTickerProviderStateMixin {
  late final AnimationController _controller;
  late final CurvedAnimation _curved;
  late final Animation<double> _opacity;

  @override
  void initState() {
    super.initState();
    _controller = AnimationController(
      vsync: this,
      duration: SuvaTokens.standard.durationBase,
      value: 1.0,
    );
    _curved = CurvedAnimation(
      parent: _controller,
      curve: SuvaTokens.standard.curveStandard,
    );
    _opacity = Tween<double>(begin: 0.72, end: 1.0).animate(_curved);
  }

  @override
  void didUpdateWidget(covariant _FadeThroughBranchView oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.currentIndex != widget.currentIndex) {
      if (MediaQuery.disableAnimationsOf(context)) {
        _controller.value = 1.0;
      } else {
        _controller
          ..duration = SuvaTokens.of(context).durationBase
          ..forward(from: 0);
      }
    }
  }

  @override
  void dispose() {
    _curved.dispose();
    _controller.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return FadeTransition(
      opacity: _opacity,
      child: widget.child,
    );
  }
}

class _NavTabItem extends StatelessWidget {
  const _NavTabItem({
    required this.icon,
    required this.label,
    required this.selected,
    required this.onTap,
  });

  final IconData icon;
  final String label;
  final bool selected;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final tokens = SuvaTokens.of(context);
    final activeColor = theme.colorScheme.primary;
    final inactiveColor = theme.colorScheme.onSurfaceVariant;
    final color = selected ? activeColor : inactiveColor;
    final motionDuration = SuvaTokens.motion(context, tokens.durationBase);

    return Expanded(
      child: Semantics(
        button: true,
        selected: selected,
        label: label,
        child: InkWell(
          onTap: onTap,
          child: SizedBox(
            height: 64,
            child: Column(
              mainAxisAlignment: MainAxisAlignment.center,
              children: [
                AnimatedContainer(
                  duration: motionDuration,
                  curve: tokens.curveStandard,
                  padding: EdgeInsets.symmetric(
                    horizontal: selected ? tokens.spaceMd : tokens.spaceXs,
                    vertical: 3,
                  ),
                  decoration: BoxDecoration(
                    color: selected
                        ? theme.colorScheme.primaryContainer.withValues(alpha: 0.7)
                        : Colors.transparent,
                    borderRadius: BorderRadius.circular(tokens.radiusPill),
                  ),
                  child: Icon(icon, color: color, size: 22),
                ),
                const SizedBox(height: 2),
                Flexible(
                  child: Text(
                    label,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: theme.textTheme.labelSmall?.copyWith(
                      color: color,
                      fontWeight: selected ? FontWeight.w800 : FontWeight.w600,
                    ),
                  ),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}

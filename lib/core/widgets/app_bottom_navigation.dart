import 'dart:math' as math;

import 'package:flutter/gestures.dart';
import 'package:flutter/material.dart';
import 'package:go_router/go_router.dart';

import '../../l10n/app_localizations.dart';
import '../theme/patient_colors.dart';
import 'patient_feedback.dart';

class AppBottomNavigation extends StatefulWidget {
  const AppBottomNavigation({super.key, this.location});

  static const List<_NavDestination> _destinations = [
    _NavDestination(
      labelKey: 'dashboard',
      icon: Icons.home_outlined,
      activeIcon: Icons.home,
      route: '/dashboard',
    ),
    _NavDestination(
      labelKey: 'assessment',
      icon: Icons.assignment_outlined,
      activeIcon: Icons.assignment,
      route: '/assessment',
    ),
    _NavDestination(
      labelKey: 'exercise',
      icon: Icons.fitness_center_outlined,
      activeIcon: Icons.fitness_center,
      route: '/exercise',
    ),
    _NavDestination(
      labelKey: 'diary',
      icon: Icons.book_outlined,
      activeIcon: Icons.book,
      route: '/bladder-diary',
    ),
    _NavDestination(
      labelKey: 'education',
      icon: Icons.school_outlined,
      activeIcon: Icons.school,
      route: '/education',
    ),
    _NavDestination(
      labelKey: 'profile',
      icon: Icons.person_outline,
      activeIcon: Icons.person,
      route: '/profile',
    ),
  ];

  static Iterable<String> get tabPaths =>
      _destinations.map((destination) => destination.route);

  final String? location;

  @override
  State<AppBottomNavigation> createState() => _AppBottomNavigationState();
}

class _AppBottomNavigationState extends State<AppBottomNavigation> {
  static const _destinations = AppBottomNavigation._destinations;

  int? _previewIndex;

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context)!;
    final currentPath = widget.location ?? GoRouterState.of(context).uri.path;
    final currentIndex = currentPath == '/'
        ? 0
        : _destinations.indexWhere((tab) => tab.route == currentPath);
    final labels = [
      l10n.navHome,
      l10n.navTests,
      l10n.exercise,
      l10n.diary,
      l10n.navLearn,
      l10n.profile,
    ];

    return SafeArea(
      top: false,
      minimum: const EdgeInsets.fromLTRB(14, 7, 14, 10),
      child: Align(
        alignment: Alignment.bottomCenter,
        heightFactor: 1,
        child: ConstrainedBox(
          constraints: const BoxConstraints(maxWidth: 550),
          child: Material(
            color: PatientColors.forest,
            elevation: 4,
            shadowColor: PatientColors.ink.withValues(alpha: 0.24),
            shape: RoundedRectangleBorder(
              borderRadius: BorderRadius.circular(28),
              side: Theme.of(context).brightness == Brightness.dark
                  ? BorderSide(color: PatientPalette.dark.border)
                  : BorderSide.none,
            ),
            clipBehavior: Clip.antiAlias,
            child: Padding(
              padding: const EdgeInsets.all(5),
              child: LayoutBuilder(
                builder: (context, constraints) {
                  final style = DefaultTextStyle.of(
                    context,
                  ).style.copyWith(fontSize: 11, fontWeight: FontWeight.w600);
                  final painter = TextPainter(
                    textDirection: Directionality.of(context),
                    textScaler: MediaQuery.textScalerOf(context),
                    maxLines: 1,
                  );
                  var widestLabel = 0.0;
                  for (final label in labels) {
                    painter.text = TextSpan(text: label, style: style);
                    painter.layout();
                    widestLabel = math.max(widestLabel, painter.width);
                  }
                  final fitsOneRow =
                      constraints.maxWidth / 6 >=
                      math.max(48.0, widestLabel + 8);
                  final columns = fitsOneRow ? 6 : 3;
                  final rows = _destinations.length ~/ columns;
                  final itemWidth = constraints.maxWidth / columns;
                  painter.maxLines = null;
                  var tallestLabel = 0.0;
                  for (final label in labels) {
                    painter.text = TextSpan(text: label, style: style);
                    painter.layout(maxWidth: math.max(0, itemWidth - 8));
                    tallestLabel = math.max(tallestLabel, painter.height);
                  }
                  painter.dispose();

                  const rowGap = 4.0;
                  final rowHeight = math.max(52.0, 36 + tallestLabel);
                  final height = rows * rowHeight + (rows - 1) * rowGap;
                  final highlight = _previewIndex ?? currentIndex;
                  final rtl = Directionality.of(context) == TextDirection.rtl;

                  int? destinationAt(Offset position) {
                    final bounds = Rect.fromLTWH(
                      0,
                      0,
                      constraints.maxWidth,
                      height,
                    );
                    if (!bounds.contains(position)) return null;
                    final column = (position.dx / itemWidth).floor().clamp(
                      0,
                      columns - 1,
                    );
                    final row = (position.dy / (rowHeight + rowGap)).floor();
                    return row * columns +
                        (rtl ? columns - column - 1 : column);
                  }

                  void preview(Offset position) {
                    final index = destinationAt(position);
                    if (index == _previewIndex) return;
                    final previous = _previewIndex ?? currentIndex;
                    setState(() => _previewIndex = index);
                    if (index != null && index != previous) {
                      PatientFeedback.selection();
                    }
                  }

                  return GestureDetector(
                    behavior: HitTestBehavior.opaque,
                    dragStartBehavior: DragStartBehavior.down,
                    onPanStart: (event) => preview(event.localPosition),
                    onPanUpdate: (event) => preview(event.localPosition),
                    onPanCancel: () => setState(() => _previewIndex = null),
                    onPanEnd: (event) {
                      final index = destinationAt(event.localPosition);
                      setState(() => _previewIndex = null);
                      if (index != null && index != currentIndex) {
                        context.go(_destinations[index].route);
                      }
                    },
                    child: SizedBox(
                      height: height,
                      child: Stack(
                        children: [
                          if (highlight >= 0)
                            AnimatedPositionedDirectional(
                              key: const ValueKey('navigation-highlight'),
                              duration: MediaQuery.disableAnimationsOf(context)
                                  ? Duration.zero
                                  : const Duration(milliseconds: 160),
                              curve: Curves.easeOutCubic,
                              start: (highlight % columns) * itemWidth,
                              top:
                                  (highlight ~/ columns) * (rowHeight + rowGap),
                              width: itemWidth,
                              height: rowHeight,
                              child: const DecoratedBox(
                                decoration: BoxDecoration(
                                  color: PatientColors.mint,
                                  borderRadius: BorderRadius.all(
                                    Radius.circular(23),
                                  ),
                                ),
                              ),
                            ),
                          Column(
                            children: [
                              for (var row = 0; row < rows; row++) ...[
                                if (row > 0) const SizedBox(height: rowGap),
                                SizedBox(
                                  height: rowHeight,
                                  child: Row(
                                    children: [
                                      for (
                                        var column = 0;
                                        column < columns;
                                        column++
                                      )
                                        Expanded(
                                          child: _buildDestination(
                                            context,
                                            _destinations[row * columns +
                                                column],
                                            label:
                                                labels[row * columns + column],
                                            selected:
                                                currentIndex ==
                                                row * columns + column,
                                            highlighted:
                                                highlight ==
                                                row * columns + column,
                                            style: style,
                                          ),
                                        ),
                                    ],
                                  ),
                                ),
                              ],
                            ],
                          ),
                        ],
                      ),
                    ),
                  );
                },
              ),
            ),
          ),
        ),
      ),
    );
  }

  Widget _buildDestination(
    BuildContext context,
    _NavDestination destination, {
    required String label,
    required bool selected,
    required bool highlighted,
    required TextStyle style,
  }) {
    final description = _getLabel(
      AppLocalizations.of(context)!,
      destination.labelKey,
    );
    final color = highlighted ? PatientColors.forest : const Color(0xFFE4F1E9);

    void navigate() {
      if (selected) return;
      PatientFeedback.selection();
      context.go(destination.route);
    }

    return Semantics(
      label: description,
      button: true,
      selected: selected,
      onTap: navigate,
      excludeSemantics: true,
      child: Tooltip(
        message: description,
        triggerMode: TooltipTriggerMode.manual,
        child: InkWell(
          onTap: navigate,
          borderRadius: BorderRadius.circular(23),
          hoverColor: Colors.white.withValues(alpha: 0.10),
          focusColor: Colors.white.withValues(alpha: 0.16),
          child: Padding(
            padding: const EdgeInsets.symmetric(horizontal: 4, vertical: 6),
            child: Column(
              mainAxisSize: MainAxisSize.min,
              mainAxisAlignment: MainAxisAlignment.center,
              children: [
                Icon(
                  highlighted ? destination.activeIcon : destination.icon,
                  size: 21,
                  color: color,
                ),
                const SizedBox(height: 3),
                Text(
                  label,
                  textAlign: TextAlign.center,
                  style: style.copyWith(color: color),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }

  String _getLabel(AppLocalizations l10n, String key) {
    switch (key) {
      case 'dashboard':
        return l10n.dashboard;
      case 'assessment':
        return l10n.navAssessment;
      case 'exercise':
        return l10n.exercise;
      case 'diary':
        return l10n.diary;
      case 'education':
        return l10n.education;
      case 'profile':
        return l10n.profile;
      default:
        return '';
    }
  }
}

class _NavDestination {
  const _NavDestination({
    required this.labelKey,
    required this.icon,
    required this.activeIcon,
    required this.route,
  });

  final String labelKey;
  final IconData icon;
  final IconData activeIcon;
  final String route;
}

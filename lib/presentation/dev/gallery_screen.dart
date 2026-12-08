import 'package:flutter/material.dart';
import 'package:suvamove/core/errors/app_failure.dart';
import 'package:suvamove/core/theme/suva_theme.dart';
import 'package:suvamove/core/widgets/offline_banner.dart';
import 'package:suvamove/core/widgets/state_widgets.dart';
import 'package:suvamove/core/widgets/suva_body_map/body_map_paths.dart';
import 'package:suvamove/core/widgets/suva_body_map/suva_body_map.dart';
import 'package:suvamove/core/widgets/suva_components.dart';
import 'package:suvamove/core/widgets/suva_pain_slider.dart';
import 'package:suvamove/core/widgets/suva_step_card.dart';
import 'package:suvamove/core/widgets/suva_sync_chip.dart';
import 'package:suvamove/data/sync/sync_models.dart';
import 'package:suvamove/domain/models/body_enums.dart';

/// Debug-only gallery showcasing every SuvaMove custom widget in light/dark
/// themes with an interactive 1.0x–2.0x text-scale slider.
class GalleryScreen extends StatefulWidget {
  /// Creates a [GalleryScreen].
  const GalleryScreen({super.key});

  @override
  State<GalleryScreen> createState() => _GalleryScreenState();
}

class _GalleryScreenState extends State<GalleryScreen> {
  bool _darkMode = false;
  double _textScale = 1.0;
  BodyView _bodyView = BodyView.front;
  BodyMapZone? _selectedZone = BodyMapZone.neck;
  int _painLevel = 6;
  Set<String> _selectedChips = {'Neck'};

  @override
  Widget build(BuildContext context) {
    final theme = _darkMode ? SuvaTheme.dark() : SuvaTheme.light();

    return Theme(
      data: theme,
      child: MediaQuery(
        data: MediaQuery.of(context).copyWith(
          textScaler: TextScaler.linear(_textScale),
        ),
        child: Scaffold(
          appBar: AppBar(
            title: const Text('Component Gallery'),
            actions: [
              IconButton(
                tooltip: 'Toggle theme',
                onPressed: () => setState(() => _darkMode = !_darkMode),
                icon: Icon(_darkMode ? Icons.light_mode : Icons.dark_mode),
              ),
            ],
          ),
          body: ListView(
            padding: const EdgeInsets.all(16),
            children: [
              SuvaCard(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      'Text Scale: ${_textScale.toStringAsFixed(1)}x',
                      style: theme.textTheme.titleSmall,
                    ),
                    Slider(
                      value: _textScale,
                      min: 1.0,
                      max: 2.0,
                      divisions: 10,
                      onChanged: (v) => setState(() => _textScale = v),
                    ),
                  ],
                ),
              ),
              const SizedBox(height: 16),
              SuvaCard(
                child: Column(
                  children: [
                    SegmentedButton<BodyView>(
                      segments: const [
                        ButtonSegment(value: BodyView.front, label: Text('Front')),
                        ButtonSegment(value: BodyView.back, label: Text('Back')),
                      ],
                      selected: {_bodyView},
                      onSelectionChanged: (s) =>
                          setState(() => _bodyView = s.first),
                    ),
                    const SizedBox(height: 12),
                    SuvaBodyMap(
                      view: _bodyView,
                      painByZone: const {
                        BodyMapZone.neck: 3,
                        BodyMapZone.shoulders: 5,
                        BodyMapZone.lowerBack: 8,
                      },
                      selectedZone: _selectedZone,
                      onZoneTap: (z) => setState(() => _selectedZone = z),
                    ),
                  ],
                ),
              ),
              const SizedBox(height: 16),
              SuvaCard(
                child: SuvaPainSlider(
                  value: _painLevel,
                  onChanged: (v) => setState(() => _painLevel = v),
                ),
              ),
              const SizedBox(height: 16),
              const SuvaStepCard(
                exerciseName: 'Seated Chin Tuck',
                instructions: 'Glide chin gently back for 3 seconds.',
                illustrationKey: 'neck_chin_tuck',
                remainingSeconds: 24,
                totalSeconds: 30,
                stepIndex: 1,
                stepCount: 4,
              ),
              const SizedBox(height: 16),
              const SuvaStepCard(
                exerciseName: 'Seated Chin Tuck (Dark)',
                instructions: 'Glide chin gently back for 3 seconds.',
                illustrationKey: 'neck_chin_tuck',
                remainingSeconds: 18,
                totalSeconds: 30,
                stepIndex: 2,
                stepCount: 4,
                darkVariant: true,
              ),
              const SizedBox(height: 16),
              Wrap(
                spacing: 8,
                runSpacing: 8,
                children: [
                  SuvaSyncChip(status: SyncStatus.synced(DateTime.now())),
                  const SuvaSyncChip(status: SyncStatus.syncing('Syncing')),
                  const SuvaSyncChip(status: SyncStatus.offline()),
                  const SuvaSyncChip(status: SyncStatus.pending(3)),
                  SuvaSyncChip(
                    status: const SyncStatus.error(NetworkFailure()),
                    onTap: () {},
                  ),
                ],
              ),
              const SizedBox(height: 12),
              const OfflineBanner(
                status: SyncStatus.offline(),
                pendingCount: 3,
              ),
              const SizedBox(height: 16),
              const SkeletonLoader(height: 64),
              const SizedBox(height: 16),
              SuvaChipGroup<String>(
                items: const ['Neck', 'Shoulders', 'Lower back'],
                selected: _selectedChips,
                labelBuilder: (s) => s,
                multiSelect: true,
                onToggle: (s) {
                  setState(() {
                    if (_selectedChips.contains(s)) {
                      _selectedChips = {..._selectedChips}..remove(s);
                    } else {
                      _selectedChips = {..._selectedChips, s};
                    }
                  });
                },
              ),
              const SizedBox(height: 16),
              const SuvaTextField(
                label: 'Routine name',
                hintText: 'e.g. Morning Neck Reset',
              ),
              const SizedBox(height: 12),
              PrimaryButton(label: 'Primary Action', onPressed: () {}),
              const SizedBox(height: 8),
              SecondaryButton(label: 'Secondary Action', onPressed: () {}),
              const SizedBox(height: 16),
              EmptyState(
                icon: Icons.inbox_outlined,
                title: 'No entries yet',
                message: 'Log your first check-in to start tracking.',
                actionLabel: 'Add entry',
                onAction: () {},
              ),
              const SizedBox(height: 12),
              ErrorView(
                failure: const NetworkFailure(),
                onRetry: () {},
              ),
            ],
          ),
        ),
      ),
    );
  }
}

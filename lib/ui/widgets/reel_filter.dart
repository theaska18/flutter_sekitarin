import 'package:fluent_ui/fluent_ui.dart';

/// Visual filter presets for video posts / Reels.
class ReelFilterOption {
  const ReelFilterOption(this.id, this.labelKey, this.matrix);

  final String id;
  final String labelKey;
  final List<double>? matrix;
}

const List<ReelFilterOption> reelFilters = [
  ReelFilterOption('none', 'Normal', null),
  ReelFilterOption('warm', 'Hangat', [
    1.08,
    0,
    0,
    0,
    8,
    0,
    1.02,
    0,
    0,
    3,
    0,
    0,
    0.90,
    0,
    0,
    0,
    0,
    0,
    1,
    0,
  ]),
  ReelFilterOption('cool', 'Sejuk', [
    0.92,
    0,
    0,
    0,
    0,
    0,
    1.02,
    0,
    0,
    2,
    0,
    0,
    1.12,
    0,
    8,
    0,
    0,
    0,
    1,
    0,
  ]),
  ReelFilterOption('mono', 'Mono', [
    0.299,
    0.587,
    0.114,
    0,
    0,
    0.299,
    0.587,
    0.114,
    0,
    0,
    0.299,
    0.587,
    0.114,
    0,
    0,
    0,
    0,
    0,
    1,
    0,
  ]),
  ReelFilterOption('retro', 'Retro', [
    0.393,
    0.769,
    0.189,
    0,
    0,
    0.349,
    0.686,
    0.168,
    0,
    0,
    0.272,
    0.534,
    0.131,
    0,
    0,
    0,
    0,
    0,
    1,
    0,
  ]),
  ReelFilterOption('vivid', 'Hidup', [
    1.30,
    -0.15,
    -0.15,
    0,
    0,
    -0.15,
    1.30,
    -0.15,
    0,
    0,
    -0.15,
    -0.15,
    1.30,
    0,
    0,
    0,
    0,
    0,
    1,
    0,
  ]),
];

ReelFilterOption reelFilterById(String? id) {
  for (final option in reelFilters) {
    if (option.id == id) return option;
  }
  return reelFilters.first;
}

/// Applies the saved filter matrix around [child].
class ReelFilterWrap extends StatelessWidget {
  const ReelFilterWrap({super.key, required this.filter, required this.child});

  final String? filter;
  final Widget child;

  @override
  Widget build(BuildContext context) {
    final option = reelFilterById(filter);
    if (option.matrix == null) return child;
    return ColorFiltered(
      colorFilter: ColorFilter.matrix(option.matrix!),
      child: child,
    );
  }
}

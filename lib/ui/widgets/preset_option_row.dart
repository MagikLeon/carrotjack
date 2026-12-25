import 'package:material_ui/material_ui.dart';

import '../theme/endfield_theme.dart';

/// Visual density preset for [PresetOptionRow].
enum PresetOptionStyle {
  /// Full-size yellow-accented buttons used in [RulesSettingsScreen].
  settings,

  /// Compact dark-accented chips used in [RoomLobbyScreen].
  lobby,
}

/// Reusable segmented preset selector shared by single-player settings and
/// multiplayer room lobby configuration panels.
class PresetOptionRow<T> extends StatelessWidget {
  const PresetOptionRow({
    super.key,
    required this.title,
    required this.values,
    required this.selected,
    required this.labelOf,
    required this.onSelected,
    this.badgeText,
    this.description,
    this.enabled = true,
    this.dimWhenDisabled = false,
    this.style = PresetOptionStyle.settings,
  });

  final String title;
  final List<T> values;
  final T selected;
  final String Function(T value) labelOf;
  final ValueChanged<T> onSelected;
  final String? badgeText;
  final String? description;
  final bool enabled;
  final bool dimWhenDisabled;
  final PresetOptionStyle style;

  @override
  Widget build(BuildContext context) {
    final isLobby = style == PresetOptionStyle.lobby;

    final optionsRow = Row(
      children: [
        for (int i = 0; i < values.length; i++) ...[
          if (i > 0) SizedBox(width: isLobby ? 5 : 6),
          Expanded(
            child: _buildChip(values[i], isLobby: isLobby),
          ),
        ],
      ],
    );

    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      mainAxisSize: MainAxisSize.min,
      children: [
        Row(
          children: [
            Text(
              title,
              style: TextStyle(
                fontSize: isLobby ? 9.5 : 13,
                fontWeight: FontWeight.w900,
                color: isLobby
                    ? EndfieldColors.textSecondary
                    : EndfieldColors.ink,
              ),
            ),
            if (badgeText != null) ...[
              const SizedBox(width: 6),
              Container(
                padding: const EdgeInsets.symmetric(
                  horizontal: 5,
                  vertical: 1.5,
                ),
                color: EndfieldColors.bgSubtle,
                child: Text(
                  badgeText!,
                  style: const TextStyle(
                    fontSize: 9,
                    fontWeight: FontWeight.w900,
                    color: EndfieldColors.textSecondary,
                  ),
                ),
              ),
            ],
          ],
        ),
        SizedBox(height: isLobby ? 4 : 6),
        Opacity(
          opacity: (!enabled && dimWhenDisabled) ? 0.45 : 1.0,
          child: IgnorePointer(
            ignoring: !enabled,
            child: optionsRow,
          ),
        ),
        if (description != null) ...[
          SizedBox(height: isLobby ? 3 : 4),
          Text(
            description!,
            maxLines: isLobby ? 1 : null,
            overflow: isLobby ? TextOverflow.ellipsis : null,
            style: TextStyle(
              fontSize: isLobby ? 9.5 : 10.5,
              color: isLobby
                  ? EndfieldColors.textMuted
                  : EndfieldColors.textSecondary,
            ),
          ),
        ],
      ],
    );
  }

  Widget _buildChip(T value, {required bool isLobby}) {
    final isSelected = selected == value;
    final Color bgColor;
    final Color borderColor;
    final Color textColor;

    if (isLobby) {
      bgColor = isSelected ? EndfieldColors.ink : EndfieldColors.bgPanelLight;
      borderColor =
          isSelected ? EndfieldColors.ink : EndfieldColors.borderBright;
      textColor = isSelected
          ? EndfieldColors.yellow
          : (enabled ? EndfieldColors.ink : EndfieldColors.textMuted);
    } else {
      bgColor = isSelected ? EndfieldColors.yellow : EndfieldColors.bgSubtle;
      borderColor = isSelected ? EndfieldColors.ink : EndfieldColors.border;
      textColor = EndfieldColors.ink;
    }

    return GestureDetector(
      onTap: enabled ? () => onSelected(value) : null,
      child: Container(
        padding: EdgeInsets.symmetric(
          vertical: isLobby ? 4.5 : 5.5,
          horizontal: isLobby ? 4 : 2,
        ),
        alignment: Alignment.center,
        decoration: BoxDecoration(
          color: bgColor,
          border: Border.all(color: borderColor),
        ),
        child: Text(
          labelOf(value),
          maxLines: 1,
          overflow: TextOverflow.ellipsis,
          style: TextStyle(
            fontSize: isLobby ? 10.5 : 12,
            fontWeight: FontWeight.w900,
            color: textColor,
          ),
        ),
      ),
    );
  }
}

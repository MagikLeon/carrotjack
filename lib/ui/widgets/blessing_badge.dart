import 'package:material_ui/material_ui.dart';

import '../../engine/catalog/blessing_build_catalog.dart';
import '../../engine/catalog/blessing_catalog.dart';
import '../../engine/models/blessing_model.dart';
import '../../state/animation_timings.dart';
import '../theme/endfield_theme.dart';
import 'wushu_icon.dart';

/// Restrained YHMX `狂想` tag for expanded reverie blessings & build recipes.
class ReverieBadge extends StatelessWidget {
  const ReverieBadge({
    super.key,
    this.fontSize = 8.5,
    this.horizontalPadding = 4.5,
    this.verticalPadding = 1.0,
    this.onDark = false,
  });

  final double fontSize;
  final double horizontalPadding;
  final double verticalPadding;
  final bool onDark;

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: EdgeInsets.symmetric(
        horizontal: horizontalPadding,
        vertical: verticalPadding,
      ),
      decoration: BoxDecoration(
        color: EndfieldColors.cyanInk,
        border: onDark
            ? Border.all(
                color: EndfieldColors.cyan.withValues(alpha: 0.85),
                width: 0.8,
              )
            : null,
      ),
      child: Text(
        '狂想',
        style: TextStyle(
          color: Colors.white,
          fontSize: fontSize,
          fontWeight: FontWeight.w900,
          height: 1.1,
        ),
      ),
    );
  }
}

class BlessingBadge extends StatelessWidget {
  const BlessingBadge({super.key, required this.owned, this.compact = false});

  final OwnedBlessing owned;
  final bool compact;

  @override
  Widget build(BuildContext context) {
    final def = BlessingCatalog.byId(owned.id);
    final color = EndfieldColors.archetypeColor(def.archetype);

    return GestureDetector(
      onTap: () => showBlessingDetailDialog(context, def, owned: owned),
      child: Container(
        padding: EdgeInsets.symmetric(
          horizontal: compact ? 6 : 8,
          vertical: compact ? 3 : 4,
        ),
        decoration: BoxDecoration(
          color: def.isSlotlessExtra
              ? EndfieldColors.ink
              : EndfieldColors.bgPanel,
          border: Border.all(
            color: def.isSlotlessExtra
                ? EndfieldColors.ink
                : EndfieldColors.borderBright,
            width: 1.0,
          ),
        ),
        child: Row(
          mainAxisSize: MainAxisSize.min,
          children: [
            BlessingIconWidget(
              id: def.id,
              size: compact ? 16 : 20,
              accentColor: color,
              isExtra: def.isSlotlessExtra,
            ),
            const SizedBox(width: 5),
            Text(
              def.name,
              style: TextStyle(
                color: def.isSlotlessExtra ? Colors.white : EndfieldColors.ink,
                fontSize: compact ? 10 : 11.5,
                fontWeight: FontWeight.w800,
              ),
            ),
            if (owned.chosenSuit != null) ...[
              const SizedBox(width: 4),
              Text(
                owned.chosenSuit!.symbol,
                style: TextStyle(
                  color: owned.chosenSuit!.isRed
                      ? EndfieldColors.magenta
                      : (def.isSlotlessExtra
                            ? EndfieldColors.cyan
                            : EndfieldColors.cyanInk),
                  fontSize: compact ? 10 : 12,
                  fontWeight: FontWeight.w900,
                ),
              ),
            ],
            if (def.isExpanded && !compact) ...[
              const SizedBox(width: 5),
              ReverieBadge(
                fontSize: 8.5,
                horizontalPadding: 4,
                verticalPadding: 1,
                onDark: def.isSlotlessExtra,
              ),
            ],
            if (def.isSlotlessExtra && !compact) ...[
              const SizedBox(width: 5),
              const Text(
                '附加',
                style: TextStyle(
                  color: EndfieldColors.yellow,
                  fontSize: 9,
                  fontWeight: FontWeight.w900,
                ),
              ),
            ],
          ],
        ),
      ),
    );
  }
}

void showBlessingDetailDialog(
  BuildContext context,
  BlessingDef def, {
  OwnedBlessing? owned,
  Set<BlessingId>? ownedBlessingIds,
  Map<BlessingId, OwnedBlessing>? ownedById,
  String ownedLabel = '已拥有',
  VoidCallback? onPreviewUltimate,
  void Function(BlessingId id)? onPreviewUltimateById,
}) {
  showDialog<void>(
    context: context,
    barrierColor: const Color(0xC410181F),
    builder: (ctx) => _BlessingDetailDialog(
      initialDef: def,
      owned: owned,
      ownedBlessingIds: ownedBlessingIds,
      ownedById: ownedById,
      ownedLabel: ownedLabel,
      onPreviewUltimate: onPreviewUltimate,
      onPreviewUltimateById: onPreviewUltimateById,
    ),
  );
}

class _BlessingHistoryEntry {
  const _BlessingHistoryEntry({required this.id, required this.buildIndex});

  final BlessingId id;
  final int buildIndex;
}

class _BlessingDetailDialog extends StatefulWidget {
  const _BlessingDetailDialog({
    required this.initialDef,
    this.owned,
    this.ownedBlessingIds,
    this.ownedById,
    required this.ownedLabel,
    this.onPreviewUltimate,
    this.onPreviewUltimateById,
  });

  final BlessingDef initialDef;
  final OwnedBlessing? owned;
  final Set<BlessingId>? ownedBlessingIds;
  final Map<BlessingId, OwnedBlessing>? ownedById;
  final String ownedLabel;
  final VoidCallback? onPreviewUltimate;
  final void Function(BlessingId id)? onPreviewUltimateById;

  @override
  State<_BlessingDetailDialog> createState() => _BlessingDetailDialogState();
}

class _BlessingDetailDialogState extends State<_BlessingDetailDialog> {
  final ScrollController _scrollController = ScrollController();
  final List<_BlessingHistoryEntry> _history = [];

  late BlessingId _currentId;
  int _selectedBuildIndex = 0;

  bool get _showOwnership =>
      widget.ownedBlessingIds != null || widget.ownedById != null;

  late final Set<BlessingId> _effectiveOwnedIds = {
    ...?widget.ownedBlessingIds,
    ...?widget.ownedById?.keys,
    if (_showOwnership && widget.owned != null) widget.owned!.id,
  };

  @override
  void initState() {
    super.initState();
    _currentId = widget.initialDef.id;
  }

  @override
  void dispose() {
    _scrollController.dispose();
    super.dispose();
  }

  OwnedBlessing? _ownedFor(BlessingId id) {
    final fromMap = widget.ownedById?[id];
    if (fromMap != null) return fromMap;
    if (widget.owned?.id == id) return widget.owned;
    return null;
  }

  bool _isOwned(BlessingId id) =>
      _showOwnership && _effectiveOwnedIds.contains(id);

  bool _isExpandedBuild(BlessingBuildDef build) =>
      build.allBlessings.any((id) => BlessingCatalog.byId(id).isExpanded);

  VoidCallback? _resolvePreviewCallback(BlessingDef def) {
    if (widget.onPreviewUltimateById != null) {
      if (MatchAnimationTimings.isUltimateBlessing(def.id)) {
        return () => widget.onPreviewUltimateById!(def.id);
      }
      return null;
    }
    if (widget.onPreviewUltimate != null && def.id == widget.initialDef.id) {
      return widget.onPreviewUltimate;
    }
    return null;
  }

  void _navigateTo(BlessingId nextId) {
    if (nextId == _currentId) return;
    setState(() {
      _history.add(
        _BlessingHistoryEntry(id: _currentId, buildIndex: _selectedBuildIndex),
      );
      _currentId = nextId;
      _selectedBuildIndex = 0;
    });
    _resetScroll();
  }

  void _navigateBack() {
    if (_history.isEmpty) return;
    setState(() {
      final prev = _history.removeLast();
      _currentId = prev.id;
      _selectedBuildIndex = prev.buildIndex;
    });
    _resetScroll();
  }

  void _resetScroll() {
    if (_scrollController.hasClients) {
      _scrollController.jumpTo(0);
    }
  }

  @override
  Widget build(BuildContext context) {
    final def = BlessingCatalog.byId(_currentId);
    final currentOwned = _ownedFor(_currentId);
    final color = EndfieldColors.archetypeColor(def.archetype);
    final previewCallback = _resolvePreviewCallback(def);
    final builds = BlessingBuildCatalog.buildsForBlessing(_currentId);
    final safeBuildIdx = builds.isEmpty
        ? 0
        : _selectedBuildIndex.clamp(0, builds.length - 1);

    final screen = MediaQuery.sizeOf(context);
    final isCompact = screen.height <= 390;
    final isTablet = screen.width >= 900 && screen.height >= 500;
    final double dialogMaxW = isTablet
        ? 580.0
        : (screen.width - 36.0).clamp(360.0, 520.0);
    final double dialogMaxH = isTablet
        ? (screen.height * 0.78).clamp(440.0, 620.0)
        : (screen.height - (isCompact ? 20.0 : 28.0)).clamp(260.0, 390.0);

    return Dialog(
      backgroundColor: Colors.transparent,
      insetPadding: EdgeInsets.symmetric(
        horizontal: 18,
        vertical: isCompact ? 10 : 14,
      ),
      child: ConstrainedBox(
        constraints: BoxConstraints(
          maxWidth: dialogMaxW,
          maxHeight: dialogMaxH,
        ),
        child: Container(
          decoration: const BoxDecoration(
            color: EndfieldColors.bgPanelLight,
            boxShadow: [
              BoxShadow(
                color: Color(0x4A050812),
                blurRadius: 48,
                offset: Offset(0, 14),
              ),
            ],
          ),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              // Fixed YHMX dark graphite header bar
              _buildHeaderBar(
                context: context,
                def: def,
                currentOwned: currentOwned,
                color: color,
                isCompact: isCompact,
              ),

              // Scrollable body
              Flexible(
                child: Scrollbar(
                  controller: _scrollController,
                  thumbVisibility: true,
                  thickness: 3,
                  radius: Radius.zero,
                  child: SingleChildScrollView(
                    controller: _scrollController,
                    padding: EdgeInsets.fromLTRB(
                      14,
                      isCompact ? 10 : 13,
                      14,
                      isCompact ? 11 : 14,
                    ),
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        _buildTitleRow(
                          context: context,
                          def: def,
                          color: color,
                          previewCallback: previewCallback,
                          isCompact: isCompact,
                        ),
                        SizedBox(height: isCompact ? 7 : 9),
                        Text(
                          def.description,
                          style: TextStyle(
                            fontSize: isCompact ? 12 : 12.5,
                            color: EndfieldColors.textBody,
                            height: 1.44,
                          ),
                        ),
                        if (def.synergyHint.isNotEmpty) ...[
                          SizedBox(height: isCompact ? 8 : 10),
                          Container(
                            width: double.infinity,
                            padding: EdgeInsets.symmetric(
                              horizontal: 9,
                              vertical: isCompact ? 6.5 : 8,
                            ),
                            decoration: const BoxDecoration(
                              color: EndfieldColors.bgSubtle,
                              border: Border(
                                left: BorderSide(
                                  color: EndfieldColors.ink,
                                  width: 3.5,
                                ),
                              ),
                            ),
                            child: Text(
                              '构筑提示：${def.synergyHint}',
                              style: const TextStyle(
                                fontSize: 11,
                                color: EndfieldColors.textSecondary,
                                fontWeight: FontWeight.w600,
                                height: 1.35,
                              ),
                            ),
                          ),
                        ],
                        if (builds.isNotEmpty) ...[
                          SizedBox(height: isCompact ? 9 : 12),
                          _buildRecommendedBuildsSection(
                            currentDef: def,
                            builds: builds,
                            selectedIndex: safeBuildIdx,
                            isCompact: isCompact,
                          ),
                        ],
                      ],
                    ),
                  ),
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }

  Widget _buildHeaderBar({
    required BuildContext context,
    required BlessingDef def,
    required OwnedBlessing? currentOwned,
    required Color color,
    required bool isCompact,
  }) {
    return Container(
      color: EndfieldColors.dialDark,
      padding: EdgeInsets.symmetric(
        horizontal: 12,
        vertical: isCompact ? 7 : 9,
      ),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.center,
        children: [
          if (_history.isNotEmpty) ...[
            GestureDetector(
              key: const Key('blessing_detail_back_button'),
              onTap: _navigateBack,
              behavior: HitTestBehavior.opaque,
              child: Container(
                padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 2),
                decoration: BoxDecoration(
                  color: const Color(0xFF282F37),
                  border: Border.all(color: EndfieldColors.yellow, width: 0.9),
                ),
                child: const Row(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    Icon(
                      Icons.arrow_back,
                      size: 11.5,
                      color: EndfieldColors.yellow,
                    ),
                    SizedBox(width: 3),
                    Text(
                      '返回',
                      style: TextStyle(
                        color: EndfieldColors.yellow,
                        fontSize: 10,
                        fontWeight: FontWeight.w900,
                      ),
                    ),
                  ],
                ),
              ),
            ),
            const SizedBox(width: 8),
          ],
          Expanded(
            child: Wrap(
              crossAxisAlignment: WrapCrossAlignment.center,
              spacing: 6,
              runSpacing: 4,
              children: [
                Container(
                  padding: const EdgeInsets.symmetric(
                    horizontal: 6,
                    vertical: 2,
                  ),
                  color: def.isSlotlessExtra ? EndfieldColors.yellow : color,
                  child: Text(
                    def.isSlotlessExtra ? '附加祝福 · 不占槽位' : def.archetype.label,
                    style: TextStyle(
                      color: def.isSlotlessExtra
                          ? EndfieldColors.ink
                          : Colors.white,
                      fontSize: 10,
                      fontWeight: FontWeight.w900,
                    ),
                  ),
                ),
                if (def.isAwakeningExtra)
                  Container(
                    padding: const EdgeInsets.symmetric(
                      horizontal: 5.5,
                      vertical: 2,
                    ),
                    color: EndfieldColors.archetypeColor(def.unlockArchetype!),
                    child: Text(
                      '${def.unlockArchetype!.label}觉醒',
                      style: const TextStyle(
                        color: Colors.white,
                        fontSize: 9.5,
                        fontWeight: FontWeight.w900,
                      ),
                    ),
                  ),
                if (def.isExpanded)
                  const ReverieBadge(
                    key: Key('blessing_detail_reverie_badge'),
                    fontSize: 9.5,
                    horizontalPadding: 5.5,
                    verticalPadding: 2,
                    onDark: true,
                  ),
                if (currentOwned?.chosenSuit != null)
                  Row(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      Text(
                        '已选：${currentOwned!.chosenSuit!.label}',
                        style: const TextStyle(
                          color: EndfieldColors.yellow,
                          fontSize: 10.5,
                          fontWeight: FontWeight.w800,
                        ),
                      ),
                      const SizedBox(width: 3),
                      ChangeGlyphIcon.suit(
                        currentOwned.chosenSuit!,
                        size: 11,
                        color: currentOwned.chosenSuit!.isRed
                            ? EndfieldColors.magenta
                            : EndfieldColors.yellow,
                      ),
                    ],
                  ),
              ],
            ),
          ),
          const SizedBox(width: 6),
          GestureDetector(
            key: const Key('blessing_detail_close_button'),
            onTap: () => Navigator.of(context).pop(),
            behavior: HitTestBehavior.opaque,
            child: const Padding(
              padding: EdgeInsets.all(2),
              child: Icon(Icons.close, size: 18, color: Colors.white),
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildTitleRow({
    required BuildContext context,
    required BlessingDef def,
    required Color color,
    required VoidCallback? previewCallback,
    required bool isCompact,
  }) {
    final ownedHere = _isOwned(def.id);
    return Row(
      crossAxisAlignment: CrossAxisAlignment.center,
      children: [
        BlessingIconWidget(
          id: def.id,
          size: isCompact ? 38 : 42,
          accentColor: color,
          isExtra: def.isSlotlessExtra,
        ),
        const SizedBox(width: 10),
        Expanded(
          child: Wrap(
            crossAxisAlignment: WrapCrossAlignment.center,
            spacing: 7,
            runSpacing: 4,
            children: [
              Text(
                def.name,
                style: TextStyle(
                  fontSize: isCompact ? 17.5 : 19,
                  fontWeight: FontWeight.w900,
                  color: EndfieldColors.ink,
                ),
              ),
              if (ownedHere)
                Container(
                  key: const Key('blessing_detail_owned_badge'),
                  padding: const EdgeInsets.symmetric(
                    horizontal: 6,
                    vertical: 2,
                  ),
                  decoration: BoxDecoration(
                    color: const Color(0xFFE5F6EE),
                    border: Border.all(
                      color: EndfieldColors.emerald,
                      width: 1.0,
                    ),
                  ),
                  child: Row(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      const Icon(
                        Icons.check_circle,
                        size: 11,
                        color: EndfieldColors.emerald,
                      ),
                      const SizedBox(width: 3),
                      Text(
                        widget.ownedLabel,
                        style: const TextStyle(
                          fontSize: 9.5,
                          fontWeight: FontWeight.w900,
                          color: EndfieldColors.emerald,
                        ),
                      ),
                    ],
                  ),
                ),
            ],
          ),
        ),
        if (previewCallback != null) ...[
          const SizedBox(width: 8),
          EndfieldButton(
            key: const Key('codex_preview_ultimate_button'),
            label: '试看动效',
            icon: Icons.play_arrow_rounded,
            compact: true,
            backgroundColor: EndfieldColors.yellow,
            foregroundColor: EndfieldColors.ink,
            borderColor: EndfieldColors.ink,
            onPressed: () {
              Navigator.of(context).pop();
              previewCallback();
            },
          ),
        ],
      ],
    );
  }

  Widget _buildRecommendedBuildsSection({
    required BlessingDef currentDef,
    required List<BlessingBuildDef> builds,
    required int selectedIndex,
    required bool isCompact,
  }) {
    final activeBuild = builds[selectedIndex];
    final accent = EndfieldColors.archetypeColor(activeBuild.archetype);
    final placement = activeBuild.placementOf(currentDef.id);

    final ownedInBuildCount = _showOwnership
        ? activeBuild.allBlessings.where(_effectiveOwnedIds.contains).length
        : 0;

    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        // Section Header
        Row(
          children: [
            const YhDiagonalStripes(
              width: 16,
              height: 8,
              color: EndfieldColors.ink,
            ),
            const SizedBox(width: 6),
            const Text(
              '推荐体系',
              style: TextStyle(
                fontSize: 12,
                fontWeight: FontWeight.w900,
                color: EndfieldColors.ink,
              ),
            ),
            if (builds.length > 1) ...[
              const SizedBox(width: 6),
              Container(
                padding: const EdgeInsets.symmetric(horizontal: 5, vertical: 1),
                color: EndfieldColors.dialDark,
                child: Text(
                  '${builds.length} 套',
                  style: const TextStyle(
                    fontSize: 9,
                    fontWeight: FontWeight.w900,
                    color: EndfieldColors.yellow,
                  ),
                ),
              ),
            ],
            const Spacer(),
            const Text(
              '4 格常规槽 · 点击芯片查看',
              style: TextStyle(
                fontSize: 9.5,
                fontWeight: FontWeight.w700,
                color: EndfieldColors.textMuted,
              ),
            ),
          ],
        ),

        // Multi-build compact top selector tabs
        if (builds.length >= 2) ...[
          const SizedBox(height: 6),
          SingleChildScrollView(
            scrollDirection: Axis.horizontal,
            child: Row(
              children: [
                for (int i = 0; i < builds.length; i++) ...[
                  if (i > 0) const SizedBox(width: 5),
                  _buildSelectorTab(
                    build: builds[i],
                    currentId: currentDef.id,
                    active: i == selectedIndex,
                    onTap: () => setState(() => _selectedBuildIndex = i),
                  ),
                ],
              ],
            ),
          ),
        ],

        const SizedBox(height: 6),

        // Active Build Industrial Schematic Table Card
        Container(
          decoration: BoxDecoration(
            color: Colors.white,
            border: Border(
              left: BorderSide(color: accent, width: 3.5),
              top: const BorderSide(color: EndfieldColors.borderBright),
              right: const BorderSide(color: EndfieldColors.borderBright),
              bottom: const BorderSide(color: EndfieldColors.borderBright),
            ),
          ),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              // Card Header: Build name + Current blessing placement pill + Owned count
              Container(
                padding: EdgeInsets.fromLTRB(
                  10,
                  isCompact ? 7 : 8,
                  10,
                  isCompact ? 7 : 8,
                ),
                decoration: const BoxDecoration(
                  color: EndfieldColors.bgPanelLight,
                  border: Border(
                    bottom: BorderSide(color: EndfieldColors.borderBright),
                  ),
                ),
                child: Row(
                  children: [
                    Expanded(
                      child: Wrap(
                        crossAxisAlignment: WrapCrossAlignment.center,
                        spacing: 6,
                        runSpacing: 4,
                        children: [
                          Text(
                            activeBuild.name,
                            style: const TextStyle(
                              fontSize: 12.5,
                              fontWeight: FontWeight.w900,
                              color: EndfieldColors.ink,
                            ),
                          ),
                          if (_isExpandedBuild(activeBuild))
                            const ReverieBadge(
                              key: Key('blessing_build_header_reverie_badge'),
                              fontSize: 8.5,
                              horizontalPadding: 4.5,
                              verticalPadding: 1.5,
                            ),
                          if (placement != null)
                            _buildPlacementBadge(placement),
                        ],
                      ),
                    ),
                    if (_showOwnership && ownedInBuildCount > 0) ...[
                      const SizedBox(width: 6),
                      Container(
                        key: const Key('blessing_build_owned_summary'),
                        padding: const EdgeInsets.symmetric(
                          horizontal: 5,
                          vertical: 1.5,
                        ),
                        decoration: BoxDecoration(
                          color: const Color(0xFFE5F6EE),
                          border: Border.all(
                            color: EndfieldColors.emerald,
                            width: 0.9,
                          ),
                        ),
                        child: Row(
                          mainAxisSize: MainAxisSize.min,
                          children: [
                            const Icon(
                              Icons.check_circle,
                              size: 10.5,
                              color: EndfieldColors.emerald,
                            ),
                            const SizedBox(width: 3),
                            Text(
                              '${widget.ownedLabel} $ownedInBuildCount',
                              style: const TextStyle(
                                fontSize: 9,
                                fontWeight: FontWeight.w900,
                                color: EndfieldColors.emerald,
                              ),
                            ),
                          ],
                        ),
                      ),
                    ],
                  ],
                ),
              ),

              // Layered Functional Group Rows (left spec label + right blessing chips)
              for (int i = 0; i < activeBuild.groups.length; i++)
                _buildTierGroupRow(
                  group: activeBuild.groups[i],
                  currentId: currentDef.id,
                  showTopDivider: i > 0,
                  isCompact: isCompact,
                ),

              // Recommended Slotless Extras Row
              if (activeBuild.recommendedExtras.isNotEmpty)
                _buildExtrasRow(
                  extras: activeBuild.recommendedExtras,
                  currentId: currentDef.id,
                  isCompact: isCompact,
                ),

              // Anti-synergy / Pitfall Warning Strip
              if (activeBuild.antiSynergyNote.isNotEmpty)
                Container(
                  width: double.infinity,
                  padding: EdgeInsets.symmetric(
                    horizontal: 10,
                    vertical: isCompact ? 6 : 7,
                  ),
                  decoration: const BoxDecoration(
                    color: Color(0xFFFFF4F1),
                    border: Border(
                      top: BorderSide(color: EndfieldColors.border),
                      left: BorderSide(
                        color: EndfieldColors.magenta,
                        width: 3.0,
                      ),
                    ),
                  ),
                  child: Row(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      const Padding(
                        padding: EdgeInsets.only(top: 1),
                        child: Icon(
                          Icons.warning_amber_rounded,
                          size: 12.5,
                          color: EndfieldColors.magenta,
                        ),
                      ),
                      const SizedBox(width: 5),
                      Expanded(
                        child: Text(
                          '避坑：${activeBuild.antiSynergyNote}',
                          style: const TextStyle(
                            fontSize: 10.5,
                            color: EndfieldColors.textBody,
                            fontWeight: FontWeight.w700,
                            height: 1.32,
                          ),
                        ),
                      ),
                    ],
                  ),
                ),
            ],
          ),
        ),
      ],
    );
  }

  Widget _buildPlacementBadge(BlessingBuildPlacement placement) {
    final (Color bg, Color fg, Color border) = switch (placement.tier) {
      BlessingBuildTier.core => (
        EndfieldColors.dialDark,
        EndfieldColors.yellow,
        EndfieldColors.ink,
      ),
      BlessingBuildTier.subCore => (
        const Color(0xFF3A4652),
        Colors.white,
        const Color(0xFF3A4652),
      ),
      BlessingBuildTier.flex => (
        EndfieldColors.bgSubtle,
        EndfieldColors.ink,
        EndfieldColors.borderBright,
      ),
      BlessingBuildTier.extra => (
        EndfieldColors.dialDark,
        EndfieldColors.yellow,
        EndfieldColors.yellow,
      ),
    };

    return Container(
      key: const Key('blessing_build_placement_badge'),
      padding: const EdgeInsets.symmetric(horizontal: 5.5, vertical: 1.5),
      decoration: BoxDecoration(
        color: bg,
        border: Border.all(color: border, width: 0.9),
      ),
      child: Text(
        '本卡：${placement.groupLabel}',
        style: TextStyle(fontSize: 9, fontWeight: FontWeight.w900, color: fg),
      ),
    );
  }

  Widget _buildTierGroupRow({
    required BlessingBuildGroup group,
    required BlessingId currentId,
    required bool showTopDivider,
    required bool isCompact,
  }) {
    final isCore = group.tier == BlessingBuildTier.core;
    final isSubCore = group.tier == BlessingBuildTier.subCore;

    final Color rowBg = isCore
        ? const Color(0xFFFCFBE8)
        : (isSubCore ? const Color(0xFFF6F8FA) : Colors.white);

    final (Color badgeBg, Color badgeFg) = switch (group.tier) {
      BlessingBuildTier.core => (
        EndfieldColors.dialDark,
        EndfieldColors.yellow,
      ),
      BlessingBuildTier.subCore => (const Color(0xFF3A4652), Colors.white),
      BlessingBuildTier.flex ||
      BlessingBuildTier.extra => (EndfieldColors.bgSubtle, EndfieldColors.ink),
    };

    return Container(
      padding: EdgeInsets.symmetric(
        horizontal: 10,
        vertical: isCompact ? 6 : 7,
      ),
      decoration: BoxDecoration(
        color: rowBg,
        border: showTopDivider
            ? const Border(top: BorderSide(color: EndfieldColors.border))
            : null,
      ),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          SizedBox(
            width: 98,
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Container(
                  padding: const EdgeInsets.symmetric(
                    horizontal: 5,
                    vertical: 1.5,
                  ),
                  color: badgeBg,
                  child: Text(
                    group.label,
                    style: TextStyle(
                      fontSize: 9.5,
                      fontWeight: FontWeight.w900,
                      color: badgeFg,
                    ),
                  ),
                ),
                if (group.pickHint.isNotEmpty) ...[
                  const SizedBox(height: 2.5),
                  Text(
                    group.pickHint,
                    style: const TextStyle(
                      fontSize: 9,
                      fontWeight: FontWeight.w700,
                      color: EndfieldColors.textMuted,
                    ),
                  ),
                ],
              ],
            ),
          ),
          const SizedBox(width: 8),
          Expanded(
            child: Wrap(
              spacing: 5,
              runSpacing: 5,
              children: [
                for (final id in group.blessings)
                  _buildBlessingChip(blessingId: id, currentId: currentId),
              ],
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildExtrasRow({
    required List<BlessingId> extras,
    required BlessingId currentId,
    required bool isCompact,
  }) {
    return Container(
      padding: EdgeInsets.symmetric(
        horizontal: 10,
        vertical: isCompact ? 6 : 7,
      ),
      decoration: const BoxDecoration(
        color: Color(0xFFF7F7F5),
        border: Border(top: BorderSide(color: EndfieldColors.border)),
      ),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          SizedBox(
            width: 98,
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Container(
                  padding: const EdgeInsets.symmetric(
                    horizontal: 5,
                    vertical: 1.5,
                  ),
                  decoration: BoxDecoration(
                    color: EndfieldColors.dialDark,
                    border: Border.all(
                      color: EndfieldColors.yellow,
                      width: 0.8,
                    ),
                  ),
                  child: const Text(
                    '推荐附加',
                    style: TextStyle(
                      fontSize: 9.5,
                      fontWeight: FontWeight.w900,
                      color: EndfieldColors.yellow,
                    ),
                  ),
                ),
                const SizedBox(height: 2.5),
                const Text(
                  '不占格',
                  style: TextStyle(
                    fontSize: 9,
                    fontWeight: FontWeight.w700,
                    color: EndfieldColors.textMuted,
                  ),
                ),
              ],
            ),
          ),
          const SizedBox(width: 8),
          Expanded(
            child: Wrap(
              spacing: 5,
              runSpacing: 5,
              children: [
                for (final id in extras)
                  _buildBlessingChip(
                    blessingId: id,
                    currentId: currentId,
                    isExtraChip: true,
                  ),
              ],
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildSelectorTab({
    required BlessingBuildDef build,
    required BlessingId currentId,
    required bool active,
    required VoidCallback onTap,
  }) {
    final tier = build.tierOf(currentId);
    final bool showTierTag =
        tier == BlessingBuildTier.core || tier == BlessingBuildTier.subCore;

    return GestureDetector(
      key: ValueKey('blessing_build_tab_${build.id}'),
      onTap: onTap,
      behavior: HitTestBehavior.opaque,
      child: Container(
        padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 4),
        decoration: BoxDecoration(
          color: active ? EndfieldColors.yellow : EndfieldColors.bgSubtle,
          border: Border.all(
            color: active ? EndfieldColors.ink : EndfieldColors.border,
            width: active ? 1.2 : 1.0,
          ),
        ),
        child: Row(
          mainAxisSize: MainAxisSize.min,
          children: [
            if (showTierTag) ...[
              Container(
                padding: const EdgeInsets.symmetric(
                  horizontal: 3.5,
                  vertical: 0.5,
                ),
                color: tier == BlessingBuildTier.core
                    ? EndfieldColors.dialDark
                    : const Color(0xFF3A4652),
                child: Text(
                  tier!.label,
                  style: TextStyle(
                    fontSize: 8.5,
                    fontWeight: FontWeight.w900,
                    color: tier == BlessingBuildTier.core
                        ? EndfieldColors.yellow
                        : Colors.white,
                  ),
                ),
              ),
              const SizedBox(width: 4),
            ],
            Text(
              build.name,
              style: TextStyle(
                fontSize: 10.5,
                fontWeight: FontWeight.w900,
                color: active ? EndfieldColors.ink : EndfieldColors.textBody,
              ),
            ),
            if (_isExpandedBuild(build)) ...[
              const SizedBox(width: 4),
              const ReverieBadge(
                fontSize: 8,
                horizontalPadding: 3.5,
                verticalPadding: 0.5,
              ),
            ],
          ],
        ),
      ),
    );
  }

  Widget _buildBlessingChip({
    required BlessingId blessingId,
    required BlessingId currentId,
    bool isExtraChip = false,
  }) {
    final def = BlessingCatalog.byId(blessingId);
    final isCurrent = blessingId == currentId;
    final owned = _isOwned(blessingId);
    final isExtra = isExtraChip || def.isSlotlessExtra;
    final accentColor = EndfieldColors.archetypeColor(def.archetype);

    final Color bgColor;
    final Color borderColor;
    final double borderWidth;
    final Color textColor;

    if (isExtra) {
      bgColor = EndfieldColors.dialDark;
      borderColor = owned
          ? EndfieldColors.emerald
          : (isCurrent ? EndfieldColors.yellow : EndfieldColors.ink);
      borderWidth = (isCurrent || owned) ? 1.6 : 1.0;
      textColor = Colors.white;
    } else if (owned && isCurrent) {
      bgColor = const Color(0xFFE5F6EE);
      borderColor = EndfieldColors.ink;
      borderWidth = 1.6;
      textColor = EndfieldColors.ink;
    } else if (owned) {
      bgColor = const Color(0xFFE5F6EE);
      borderColor = EndfieldColors.emerald;
      borderWidth = 1.3;
      textColor = EndfieldColors.ink;
    } else if (isCurrent) {
      bgColor = const Color(0xFFFFFBD1);
      borderColor = EndfieldColors.ink;
      borderWidth = 1.6;
      textColor = EndfieldColors.ink;
    } else {
      bgColor = EndfieldColors.bgPanelLight;
      borderColor = EndfieldColors.borderBright;
      borderWidth = 1.0;
      textColor = EndfieldColors.ink;
    }

    return GestureDetector(
      key: ValueKey('blessing_build_chip_${blessingId.name}'),
      onTap: isCurrent ? null : () => _navigateTo(blessingId),
      behavior: HitTestBehavior.opaque,
      child: Container(
        padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 3.5),
        decoration: BoxDecoration(
          color: bgColor,
          border: Border.all(color: borderColor, width: borderWidth),
        ),
        child: Row(
          mainAxisSize: MainAxisSize.min,
          children: [
            BlessingIconWidget(
              id: def.id,
              size: 16,
              accentColor: accentColor,
              isExtra: isExtra,
            ),
            const SizedBox(width: 4),
            Text(
              def.name,
              style: TextStyle(
                fontSize: 10.5,
                fontWeight: FontWeight.w800,
                color: textColor,
              ),
            ),
            if (def.isExpanded) ...[
              const SizedBox(width: 4),
              ReverieBadge(
                key: ValueKey('blessing_build_chip_reverie_${blessingId.name}'),
                fontSize: 8,
                horizontalPadding: 3.5,
                verticalPadding: 0.5,
                onDark: isExtra,
              ),
            ],
            if (owned) ...[
              const SizedBox(width: 3.5),
              Icon(
                Icons.check_circle,
                size: 11,
                color: isExtra ? EndfieldColors.yellow : EndfieldColors.emerald,
              ),
            ],
            if (isCurrent) ...[
              const SizedBox(width: 4),
              Container(
                padding: const EdgeInsets.symmetric(
                  horizontal: 3,
                  vertical: 0.5,
                ),
                color: isExtra ? EndfieldColors.yellow : EndfieldColors.ink,
                child: Text(
                  '当前',
                  style: TextStyle(
                    fontSize: 8,
                    fontWeight: FontWeight.w900,
                    color: isExtra ? EndfieldColors.ink : Colors.white,
                  ),
                ),
              ),
            ] else ...[
              const SizedBox(width: 2),
              Icon(
                Icons.chevron_right,
                size: 11,
                color: isExtra
                    ? EndfieldColors.dialMuted
                    : EndfieldColors.textMuted,
              ),
            ],
          ],
        ),
      ),
    );
  }
}

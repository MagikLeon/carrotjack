import 'dart:async';
import 'dart:math' as math;

import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';

import '../../audio/sound_service.dart';
import '../../engine/catalog/blessing_catalog.dart';
import '../../engine/catalog/pack_catalog.dart';
import '../../engine/catalog/round_modifier_catalog.dart';
import '../../engine/models/blessing_model.dart';
import '../../engine/models/card_model.dart';
import '../../engine/models/round_modifier_model.dart';
import '../../engine/models/trigger_event.dart';
import '../../state/animation_timings.dart';
import '../../state/match_controller.dart';
import '../theme/endfield_theme.dart';
import '../widgets/blessing_badge.dart';
import '../widgets/playing_card_widget.dart';
import '../widgets/ultimate_vfx_overlay.dart';
import '../widgets/wushu_icon.dart';

class CodexScreen extends ConsumerStatefulWidget {
  const CodexScreen({super.key});

  @override
  ConsumerState<CodexScreen> createState() => _CodexScreenState();
}

class _CodexScreenState extends ConsumerState<CodexScreen> {
  int _tab = 0; // 0: 巫术祝福, 1: 卡包与变化, 2: 附术, 3: 异变
  BlessingSource? _selectedSource;
  BlessingArchetype? _selectedArchetype;
  final TextEditingController _searchController = TextEditingController();
  String _query = '';
  int _previewEmberTier = 2;
  TriggerEvent? _previewEvent;
  int _previewSeq = 0;

  @override
  void dispose() {
    _searchController.dispose();
    super.dispose();
  }

  List<BlessingDef> _sourceFilteredBlessings() {
    return switch (_selectedSource) {
      null => BlessingCatalog.all,
      BlessingSource.official => BlessingCatalog.officialBlessings,
      BlessingSource.expanded => BlessingCatalog.expandedBlessings,
    };
  }

  int _sourceFilteredPackCount() {
    if (_selectedSource == BlessingSource.expanded) return 0;
    return PackCatalog.allCardPacks.length + PackCatalog.allChangePacks.length;
  }

  List<CardEnchantment> _sourceFilteredEnchantments() {
    return switch (_selectedSource) {
      null => PackCatalog.allEnchantments,
      BlessingSource.official => CardEnchantment.basicValues,
      BlessingSource.expanded =>
        PackCatalog.allEnchantments
            .where((e) => e.isExpanded)
            .toList(growable: false),
    };
  }

  List<RoundModifierDef> _sourceFilteredModifiers() {
    return switch (_selectedSource) {
      null => RoundModifierCatalog.all,
      BlessingSource.official => RoundModifierCatalog.officialModifiers,
      BlessingSource.expanded => RoundModifierCatalog.expandedModifiers,
    };
  }

  bool _matchesArchetype(BlessingDef def, BlessingArchetype arch) {
    return def.archetype == arch || def.unlockArchetype == arch;
  }

  void _playUltimatePreview(BlessingId id) {
    final ev = UltimateVfxOverlay.previewEventFor(id, seq: ++_previewSeq);
    if (ev == null) return;
    final settings = ref.read(appSettingsProvider);
    if (settings.hapticsEnabled) {
      if (id == BlessingId.sanWeiMoWang || id == BlessingId.moWeiZhiJin) {
        HapticFeedback.heavyImpact();
      } else {
        HapticFeedback.mediumImpact();
      }
    }
    if (settings.sfxEnabled) {
      final sfx = GameSfx.forUltimateBlessing(id) ?? GameSfx.blessingTrigger;
      unawaited(SoundService.instance.play(sfx, enabled: true));
    }
    setState(() => _previewEvent = ev);
  }

  void _showModifierDetailDialog(BuildContext context, RoundModifierDef def) {
    showDialog<void>(
      context: context,
      barrierColor: const Color(0xC410181F),
      builder: (ctx) {
        final screen = MediaQuery.sizeOf(ctx);
        final isCompact = screen.height <= 390;
        return Dialog(
          backgroundColor: Colors.transparent,
          insetPadding: EdgeInsets.symmetric(
            horizontal: 20,
            vertical: isCompact ? 12 : 16,
          ),
          child: ConstrainedBox(
            constraints: const BoxConstraints(maxWidth: 440),
            child: Container(
              decoration: const BoxDecoration(
                color: EndfieldColors.bgPanelLight,
                boxShadow: [
                  BoxShadow(
                    color: Color(0x4A050812),
                    blurRadius: 40,
                    offset: Offset(0, 12),
                  ),
                ],
              ),
              child: Column(
                mainAxisSize: MainAxisSize.min,
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  Container(
                    color: EndfieldColors.dialDark,
                    padding: const EdgeInsets.symmetric(
                      horizontal: 12,
                      vertical: 8,
                    ),
                    child: Row(
                      children: [
                        const Text(
                          '牌局异变 // ROUND MODIFIER',
                          style: TextStyle(
                            fontSize: 10,
                            fontWeight: FontWeight.w900,
                            color: EndfieldColors.cyan,
                            letterSpacing: 0.6,
                          ),
                        ),
                        const SizedBox(width: 6),
                        const ReverieBadge(
                          fontSize: 9,
                          horizontalPadding: 5,
                          verticalPadding: 1.5,
                          onDark: true,
                        ),
                        const Spacer(),
                        GestureDetector(
                          onTap: () => Navigator.of(ctx).pop(),
                          behavior: HitTestBehavior.opaque,
                          child: const Padding(
                            padding: EdgeInsets.all(2),
                            child: Icon(
                              Icons.close,
                              size: 17,
                              color: Colors.white,
                            ),
                          ),
                        ),
                      ],
                    ),
                  ),
                  Padding(
                    padding: const EdgeInsets.fromLTRB(14, 12, 14, 14),
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        Row(
                          children: [
                            ModifierIconWidget(id: def.id, size: 38),
                            const SizedBox(width: 10),
                            Expanded(
                              child: Column(
                                crossAxisAlignment: CrossAxisAlignment.start,
                                children: [
                                  Text(
                                    def.name,
                                    style: const TextStyle(
                                      fontSize: 17,
                                      fontWeight: FontWeight.w900,
                                      color: EndfieldColors.ink,
                                    ),
                                  ),
                                  if (def.conditionTag != null) ...[
                                    const SizedBox(height: 2),
                                    Container(
                                      padding: const EdgeInsets.symmetric(
                                        horizontal: 5,
                                        vertical: 1,
                                      ),
                                      color: EndfieldColors.bgSubtle,
                                      child: Text(
                                        def.conditionTag!,
                                        style: const TextStyle(
                                          fontSize: 9.5,
                                          fontWeight: FontWeight.w800,
                                          color: EndfieldColors.textSecondary,
                                        ),
                                      ),
                                    ),
                                  ],
                                ],
                              ),
                            ),
                          ],
                        ),
                        const SizedBox(height: 10),
                        Text(
                          def.description,
                          style: const TextStyle(
                            fontSize: 12,
                            color: EndfieldColors.textBody,
                            height: 1.45,
                          ),
                        ),
                      ],
                    ),
                  ),
                ],
              ),
            ),
          ),
        );
      },
    );
  }

  @override
  Widget build(BuildContext context) {
    final animationSpeed = ref.watch(appSettingsProvider).animationSpeed;
    final screenWidth = MediaQuery.sizeOf(context).width;
    final isCompactWidth = screenWidth < 860;

    final sourceBlessings = _sourceFilteredBlessings();
    final uniqueBlessingCount = sourceBlessings.map((b) => b.id).toSet().length;
    final packCount = _sourceFilteredPackCount();
    final sourceEnchantments = _sourceFilteredEnchantments();
    final sourceModifiers = _sourceFilteredModifiers();

    return Scaffold(
      body: EndfieldGridBackground(
        child: SafeArea(
          child: Stack(
            children: [
              Padding(
                padding: const EdgeInsets.fromLTRB(16, 10, 16, 10),
                child: Column(
                  children: [
                    // Header (YHMX flat editorial header with 4 tabs + global 3-segment source toggle)
                    Row(
                      children: [
                        EndfieldButton(
                          label: '返回',
                          icon: Icons.arrow_back,
                          compact: true,
                          backgroundColor: EndfieldColors.dialDark,
                          foregroundColor: Colors.white,
                          onPressed: () => Navigator.of(context).pop(),
                        ),
                        SizedBox(width: isCompactWidth ? 8 : 10),
                        YhDiagonalStripes(
                          width: isCompactWidth ? 16 : 20,
                          height: 10,
                        ),
                        const SizedBox(width: 6),
                        Text(
                          '巫术图鉴',
                          style: TextStyle(
                            fontSize: isCompactWidth ? 15 : 16,
                            fontWeight: FontWeight.w900,
                            color: EndfieldColors.ink,
                          ),
                        ),
                        SizedBox(width: isCompactWidth ? 8 : 12),
                        Expanded(
                          child: SingleChildScrollView(
                            scrollDirection: Axis.horizontal,
                            child: Row(
                              children: [
                                _tabChip(
                                  '巫术祝福 ($uniqueBlessingCount)',
                                  0,
                                  key: const Key('codex_tab_blessings'),
                                  compact: isCompactWidth,
                                ),
                                const SizedBox(width: 5),
                                _tabChip(
                                  '卡包与变化 ($packCount)',
                                  1,
                                  key: const Key('codex_tab_packs'),
                                  compact: isCompactWidth,
                                ),
                                const SizedBox(width: 5),
                                _tabChip(
                                  '附术 (${sourceEnchantments.length})',
                                  2,
                                  key: const Key('codex_tab_enchantments'),
                                  compact: isCompactWidth,
                                ),
                                const SizedBox(width: 5),
                                _tabChip(
                                  '异变 (${sourceModifiers.length})',
                                  3,
                                  key: const Key('codex_tab_modifiers'),
                                  compact: isCompactWidth,
                                ),
                              ],
                            ),
                          ),
                        ),
                        const SizedBox(width: 8),
                        _buildGlobalSourceToggle(),
                      ],
                    ),
                    const SizedBox(height: 8),

                    // Tab 0 compact single filter row: Archetype strip + right-docked search input
                    if (_tab == 0) ...[
                      SizedBox(
                        height: 28,
                        child: Row(
                          children: [
                            Expanded(
                              child: ListView(
                                key: const Key('codex_archetype_list'),
                                scrollDirection: Axis.horizontal,
                                children: [
                                  _filterGroupTag('流派'),
                                  const SizedBox(width: 6),
                                  _archetypeFilter(
                                    null,
                                    '全部流派 ($uniqueBlessingCount)',
                                    key: const Key(
                                      'codex_archetype_filter_all',
                                    ),
                                  ),
                                  for (final arch
                                      in BlessingArchetype.values) ...[
                                    const SizedBox(width: 6),
                                    _archetypeFilter(
                                      arch,
                                      '${arch.label} (${sourceBlessings.where((b) => _matchesArchetype(b, arch)).map((b) => b.id).toSet().length})',
                                    ),
                                  ],
                                ],
                              ),
                            ),
                            const SizedBox(width: 8),
                            SizedBox(
                              width: isCompactWidth ? 138 : 162,
                              height: 28,
                              child: TextField(
                                key: const Key('codex_blessing_search_field'),
                                controller: _searchController,
                                onChanged: (v) =>
                                    setState(() => _query = v.trim()),
                                style: const TextStyle(
                                  fontSize: 11.5,
                                  color: EndfieldColors.ink,
                                ),
                                decoration: InputDecoration(
                                  hintText: '搜索祝福...',
                                  hintStyle: const TextStyle(
                                    fontSize: 11,
                                    color: EndfieldColors.textMuted,
                                  ),
                                  prefixIcon: const Icon(
                                    Icons.search,
                                    size: 14,
                                    color: EndfieldColors.textMuted,
                                  ),
                                  prefixIconConstraints: const BoxConstraints(
                                    minWidth: 26,
                                    minHeight: 26,
                                  ),
                                  suffixIcon: _query.isNotEmpty
                                      ? GestureDetector(
                                          key: const Key(
                                            'codex_blessing_search_clear',
                                          ),
                                          onTap: () {
                                            _searchController.clear();
                                            setState(() => _query = '');
                                          },
                                          child: const Icon(
                                            Icons.close,
                                            size: 13,
                                            color: EndfieldColors.textMuted,
                                          ),
                                        )
                                      : null,
                                  suffixIconConstraints: const BoxConstraints(
                                    minWidth: 24,
                                    minHeight: 24,
                                  ),
                                  isDense: true,
                                  filled: true,
                                  fillColor: Colors.white,
                                  contentPadding: const EdgeInsets.symmetric(
                                    horizontal: 6,
                                    vertical: 5,
                                  ),
                                  border: const OutlineInputBorder(
                                    borderRadius: BorderRadius.zero,
                                    borderSide: BorderSide(
                                      color: EndfieldColors.borderBright,
                                    ),
                                  ),
                                  enabledBorder: const OutlineInputBorder(
                                    borderRadius: BorderRadius.zero,
                                    borderSide: BorderSide(
                                      color: EndfieldColors.borderBright,
                                    ),
                                  ),
                                  focusedBorder: const OutlineInputBorder(
                                    borderRadius: BorderRadius.zero,
                                    borderSide: BorderSide(
                                      color: EndfieldColors.ink,
                                      width: 1.3,
                                    ),
                                  ),
                                ),
                              ),
                            ),
                          ],
                        ),
                      ),
                      const SizedBox(height: 6),
                    ],

                    Expanded(
                      child: _buildTabContent(
                        sourceBlessings: sourceBlessings,
                        sourceEnchantments: sourceEnchantments,
                        sourceModifiers: sourceModifiers,
                      ),
                    ),
                  ],
                ),
              ),
              if (_previewEvent != null)
                Positioned.fill(
                  child: GestureDetector(
                    key: const Key('codex_preview_dismiss_barrier'),
                    behavior: HitTestBehavior.opaque,
                    onTap: () => setState(() => _previewEvent = null),
                    child: UltimateVfxOverlay(
                      event: _previewEvent,
                      animationSpeed: animationSpeed,
                      resolvedSuit: _previewEvent?.blessingId != null
                          ? UltimateVfxOverlay.previewSuitFor(
                              _previewEvent!.blessingId!,
                            )
                          : null,
                      onCompleted: () {
                        if (mounted) {
                          setState(() => _previewEvent = null);
                        }
                      },
                    ),
                  ),
                ),
            ],
          ),
        ),
      ),
    );
  }

  Widget _buildGlobalSourceToggle() {
    return SizedBox(
      width: 132,
      height: 28,
      child: Container(
        decoration: BoxDecoration(
          color: EndfieldColors.bgSubtle,
          border: Border.all(color: EndfieldColors.ink, width: 1.1),
        ),
        child: Row(
          children: [
            _globalSourceSegment(
              source: null,
              label: '全部',
              key: const Key('codex_source_filter_all'),
            ),
            const VerticalDivider(
              width: 1,
              thickness: 1,
              color: EndfieldColors.borderBright,
            ),
            _globalSourceSegment(
              source: BlessingSource.official,
              label: '原版',
              key: const Key('codex_source_filter_official'),
            ),
            const VerticalDivider(
              width: 1,
              thickness: 1,
              color: EndfieldColors.borderBright,
            ),
            _globalSourceSegment(
              source: BlessingSource.expanded,
              label: '狂想',
              key: const Key('codex_source_filter_expanded'),
              highlightCyan: true,
            ),
          ],
        ),
      ),
    );
  }

  Widget _globalSourceSegment({
    required BlessingSource? source,
    required String label,
    required Key key,
    bool highlightCyan = false,
  }) {
    final active = _selectedSource == source;
    final activeBg = highlightCyan
        ? EndfieldColors.cyanInk
        : EndfieldColors.dialDark;
    return Expanded(
      child: GestureDetector(
        key: key,
        behavior: HitTestBehavior.opaque,
        onTap: () => setState(() => _selectedSource = source),
        child: Container(
          alignment: Alignment.center,
          color: active ? activeBg : Colors.white,
          child: Text(
            label,
            maxLines: 1,
            style: TextStyle(
              fontSize: 11,
              fontWeight: FontWeight.w900,
              color: active
                  ? Colors.white
                  : (highlightCyan
                        ? EndfieldColors.cyanInk
                        : EndfieldColors.textBody),
            ),
          ),
        ),
      ),
    );
  }

  Widget _tabChip(
    String label,
    int index, {
    required Key key,
    bool compact = false,
  }) {
    final active = _tab == index;
    return GestureDetector(
      key: key,
      onTap: () => setState(() => _tab = index),
      child: Container(
        padding: EdgeInsets.symmetric(
          horizontal: compact ? 8 : 10,
          vertical: 5,
        ),
        decoration: BoxDecoration(
          color: active ? Colors.white : Colors.transparent,
          border: Border(
            bottom: BorderSide(
              color: active ? EndfieldColors.yellow : EndfieldColors.border,
              width: active ? 4 : 1,
            ),
          ),
        ),
        child: Text(
          label,
          style: TextStyle(
            fontSize: compact ? 11 : 11.5,
            fontWeight: FontWeight.w900,
            color: active ? EndfieldColors.ink : EndfieldColors.textSecondary,
          ),
        ),
      ),
    );
  }

  Widget _filterGroupTag(String label) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 7, vertical: 3),
      alignment: Alignment.center,
      color: EndfieldColors.dialDark,
      child: Text(
        label,
        style: const TextStyle(
          fontSize: 10,
          fontWeight: FontWeight.w900,
          color: EndfieldColors.dialInk,
        ),
      ),
    );
  }

  Widget _archetypeFilter(BlessingArchetype? arch, String label, {Key? key}) {
    final active = _selectedArchetype == arch;
    return GestureDetector(
      key: key,
      onTap: () => setState(() => _selectedArchetype = arch),
      child: Container(
        padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 3),
        alignment: Alignment.center,
        decoration: BoxDecoration(
          color: active ? EndfieldColors.yellow : EndfieldColors.bgSubtle,
          border: Border.all(
            color: active ? EndfieldColors.ink : EndfieldColors.border,
          ),
        ),
        child: Text(
          label,
          style: TextStyle(
            fontSize: 11,
            fontWeight: FontWeight.w800,
            color: active ? EndfieldColors.ink : EndfieldColors.textBody,
          ),
        ),
      ),
    );
  }

  Widget _buildEmptySourceState({
    required String code,
    required String title,
    required String subtitle,
    String actionLabel = '查看全部',
    VoidCallback? onAction,
  }) {
    return Center(
      child: ConstrainedBox(
        constraints: const BoxConstraints(maxWidth: 440),
        child: ChamferPanel(
          color: Colors.white,
          borderColor: EndfieldColors.borderBright,
          accentStripeColor: EndfieldColors.cyanInk,
          padding: const EdgeInsets.fromLTRB(18, 16, 16, 16),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Row(
                children: [
                  const YhDiagonalStripes(
                    width: 18,
                    height: 9,
                    color: EndfieldColors.cyanInk,
                  ),
                  const SizedBox(width: 8),
                  Text(
                    code,
                    style: const TextStyle(
                      fontSize: 9.5,
                      fontWeight: FontWeight.w900,
                      color: EndfieldColors.textMuted,
                      letterSpacing: 0.7,
                    ),
                  ),
                ],
              ),
              const SizedBox(height: 8),
              Text(
                title,
                style: const TextStyle(
                  fontSize: 14.5,
                  fontWeight: FontWeight.w900,
                  color: EndfieldColors.ink,
                ),
              ),
              const SizedBox(height: 5),
              Text(
                subtitle,
                style: const TextStyle(
                  fontSize: 11.5,
                  color: EndfieldColors.textSecondary,
                  height: 1.4,
                ),
              ),
              const SizedBox(height: 12),
              EndfieldButton(
                key: const Key('codex_empty_view_all_button'),
                label: actionLabel,
                icon: Icons.filter_alt_off,
                compact: true,
                backgroundColor: EndfieldColors.dialDark,
                foregroundColor: Colors.white,
                onPressed:
                    onAction ?? () => setState(() => _selectedSource = null),
              ),
            ],
          ),
        ),
      ),
    );
  }

  Widget _buildTabContent({
    required List<BlessingDef> sourceBlessings,
    required List<CardEnchantment> sourceEnchantments,
    required List<RoundModifierDef> sourceModifiers,
  }) {
    if (_tab == 0) {
      return _buildBlessingsTab(sourceBlessings);
    }
    if (_tab == 1) {
      return _buildPacksTab();
    }
    if (_tab == 2) {
      return _buildEnchantmentsTab(sourceEnchantments);
    }
    return _buildModifiersTab(sourceModifiers);
  }

  Widget _buildBlessingsTab(List<BlessingDef> sourceBlessings) {
    final seen = <BlessingId>{};
    final list = <BlessingDef>[];
    for (final b in sourceBlessings) {
      if (_selectedArchetype != null &&
          !_matchesArchetype(b, _selectedArchetype!)) {
        continue;
      }
      if (_query.isNotEmpty &&
          !(b.name.contains(_query) ||
              b.description.contains(_query) ||
              b.synergyHint.contains(_query))) {
        continue;
      }
      if (seen.add(b.id)) {
        list.add(b);
      }
    }

    if (list.isEmpty) {
      return _buildEmptySourceState(
        code: 'EMPTY // 筛选无匹配条目',
        title: '当前筛选条件下没有匹配的巫术祝福',
        subtitle: '可切换顶栏「全部 / 原版 / 狂想」来源、重置流派筛选或清空搜索关键词。',
        actionLabel: '重置筛选',
        onAction: () {
          _searchController.clear();
          setState(() {
            _selectedSource = null;
            _selectedArchetype = null;
            _query = '';
          });
        },
      );
    }

    return GridView.builder(
      gridDelegate: const SliverGridDelegateWithMaxCrossAxisExtent(
        maxCrossAxisExtent: 265,
        mainAxisSpacing: 8,
        crossAxisSpacing: 8,
        childAspectRatio: 1.9,
      ),
      itemCount: list.length,
      itemBuilder: (ctx, idx) {
        final def = list[idx];
        final color = EndfieldColors.archetypeColor(def.archetype);
        final hasUltimateVfx = MatchAnimationTimings.isUltimateBlessing(def.id);
        return GestureDetector(
          onTap: () => showBlessingDetailDialog(
            ctx,
            def,
            onPreviewUltimateById: _playUltimatePreview,
          ),
          child: Container(
            decoration: BoxDecoration(
              color: def.isSlotlessExtra
                  ? EndfieldColors.dialDark
                  : Colors.white,
              border: Border(
                top: const BorderSide(color: EndfieldColors.border),
                left: BorderSide(
                  color: def.isSlotlessExtra ? EndfieldColors.yellow : color,
                  width: 3.5,
                ),
                right: const BorderSide(color: EndfieldColors.border),
                bottom: const BorderSide(
                  color: EndfieldColors.borderBright,
                  width: 1.2,
                ),
              ),
            ),
            padding: const EdgeInsets.fromLTRB(9, 8, 9, 8),
            child: Row(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                BlessingIconWidget(
                  id: def.id,
                  size: 38,
                  accentColor: color,
                  isExtra: def.isSlotlessExtra,
                ),
                const SizedBox(width: 8),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Row(
                        children: [
                          Expanded(
                            child: Text(
                              def.name,
                              maxLines: 1,
                              overflow: TextOverflow.ellipsis,
                              style: TextStyle(
                                fontSize: 13,
                                fontWeight: FontWeight.w900,
                                color: def.isSlotlessExtra
                                    ? Colors.white
                                    : EndfieldColors.ink,
                              ),
                            ),
                          ),
                          if (def.isExpanded) ...[
                            ReverieBadge(
                              key: ValueKey(
                                'codex_blessing_reverie_${def.id.name}',
                              ),
                              fontSize: 8.5,
                              horizontalPadding: 4,
                              verticalPadding: 1,
                              onDark: def.isSlotlessExtra,
                            ),
                            const SizedBox(width: 4),
                          ],
                          if (hasUltimateVfx) ...[
                            Container(
                              padding: const EdgeInsets.symmetric(
                                horizontal: 4,
                                vertical: 1,
                              ),
                              color: EndfieldColors.yellow,
                              child: const Text(
                                '动效',
                                style: TextStyle(
                                  fontSize: 8.5,
                                  fontWeight: FontWeight.w900,
                                  color: EndfieldColors.ink,
                                ),
                              ),
                            ),
                            const SizedBox(width: 4),
                          ],
                          Container(
                            padding: const EdgeInsets.symmetric(
                              horizontal: 5,
                              vertical: 1,
                            ),
                            color: def.isSlotlessExtra
                                ? EndfieldColors.yellow
                                : EndfieldColors.bgSubtle,
                            child: Text(
                              def.isSlotlessExtra
                                  ? '附加·10金'
                                  : def.archetype.label,
                              style: TextStyle(
                                fontSize: 8.5,
                                fontWeight: FontWeight.w900,
                                color: def.isSlotlessExtra
                                    ? EndfieldColors.ink
                                    : EndfieldColors.textSecondary,
                              ),
                            ),
                          ),
                        ],
                      ),
                      const SizedBox(height: 3),
                      Expanded(
                        child: LayoutBuilder(
                          builder: (context, constraints) {
                            const descFontSize = 10.5;
                            const descHeight = 1.26;
                            final scaledFontSize = MediaQuery.textScalerOf(
                              context,
                            ).scale(descFontSize);
                            final lineHeight = scaledFontSize * descHeight;
                            final maxLines = lineHeight > 0
                                ? (constraints.maxHeight / lineHeight)
                                      .floor()
                                      .clamp(1, 10)
                                : 5;
                            return Text(
                              def.description,
                              maxLines: maxLines,
                              overflow: TextOverflow.ellipsis,
                              strutStyle: const StrutStyle(
                                fontSize: descFontSize,
                                height: descHeight,
                                forceStrutHeight: true,
                              ),
                              style: TextStyle(
                                fontSize: descFontSize,
                                color: def.isSlotlessExtra
                                    ? EndfieldColors.dialMuted
                                    : EndfieldColors.textBody,
                                height: descHeight,
                              ),
                            );
                          },
                        ),
                      ),
                    ],
                  ),
                ),
              ],
            ),
          ),
        );
      },
    );
  }

  Widget _buildPacksTab() {
    if (_selectedSource == BlessingSource.expanded) {
      return _buildEmptySourceState(
        code: 'REVERIE // 暂无独立卡包或变化包',
        title: '狂想扩展暂未新增独立卡牌包与变化包',
        subtitle:
            '全部 8 种卡牌包与 3 种变化包归属原版基础内容；狂想模式下「附术牌包 / 随机变化 / 附术变化」会自动纳入附术·火种。',
      );
    }

    return Row(
      children: [
        Expanded(
          flex: 3,
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Container(
                color: EndfieldColors.dialDark,
                padding: const EdgeInsets.symmetric(
                  horizontal: 10,
                  vertical: 5,
                ),
                child: const Text(
                  '卡牌包（8种 · 1 金块 · 3 选 1 加入牌库）',
                  style: TextStyle(
                    fontSize: 11.5,
                    fontWeight: FontWeight.w900,
                    color: EndfieldColors.cyan,
                  ),
                ),
              ),
              const SizedBox(height: 6),
              Expanded(
                child: GridView.builder(
                  gridDelegate: const SliverGridDelegateWithFixedCrossAxisCount(
                    crossAxisCount: 2,
                    mainAxisSpacing: 8,
                    crossAxisSpacing: 8,
                    childAspectRatio: 2.4,
                  ),
                  itemCount: PackCatalog.allCardPacks.length,
                  itemBuilder: (_, i) {
                    final pack = PackCatalog.allCardPacks[i];
                    return ChamferPanel(
                      color: Colors.white,
                      borderColor: EndfieldColors.borderBright,
                      accentStripeColor: EndfieldColors.cyan,
                      padding: const EdgeInsets.fromLTRB(10, 7, 9, 7),
                      child: Row(
                        children: [
                          PackIconWidget(cardPackType: pack, size: 46),
                          const SizedBox(width: 8),
                          Expanded(
                            child: Column(
                              crossAxisAlignment: CrossAxisAlignment.start,
                              mainAxisAlignment: MainAxisAlignment.center,
                              children: [
                                Text(
                                  pack.label,
                                  maxLines: 1,
                                  overflow: TextOverflow.ellipsis,
                                  style: const TextStyle(
                                    fontSize: 12.5,
                                    fontWeight: FontWeight.w900,
                                    color: EndfieldColors.ink,
                                  ),
                                ),
                                const SizedBox(height: 2),
                                Text(
                                  pack.description,
                                  maxLines: 2,
                                  overflow: TextOverflow.ellipsis,
                                  style: const TextStyle(
                                    fontSize: 10.5,
                                    color: EndfieldColors.textBody,
                                  ),
                                ),
                              ],
                            ),
                          ),
                        ],
                      ),
                    );
                  },
                ),
              ),
            ],
          ),
        ),
        const SizedBox(width: 12),
        Expanded(
          flex: 2,
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Container(
                color: EndfieldColors.dialDark,
                padding: const EdgeInsets.symmetric(
                  horizontal: 10,
                  vertical: 5,
                ),
                child: const Text(
                  '变化包（3种 · 2 金块 · 7 选 1 改造/删牌）',
                  style: TextStyle(
                    fontSize: 11.5,
                    fontWeight: FontWeight.w900,
                    color: EndfieldColors.yellow,
                  ),
                ),
              ),
              const SizedBox(height: 6),
              Expanded(
                child: ListView.separated(
                  itemCount: PackCatalog.allChangePacks.length,
                  separatorBuilder: (_, _) => const SizedBox(height: 8),
                  itemBuilder: (_, i) {
                    final ch = PackCatalog.allChangePacks[i];
                    return ChamferPanel(
                      color: Colors.white,
                      borderColor: EndfieldColors.borderBright,
                      accentStripeColor: EndfieldColors.magenta,
                      padding: const EdgeInsets.fromLTRB(10, 8, 10, 8),
                      child: Row(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          const PackIconWidget(isChange: true, size: 42),
                          const SizedBox(width: 8),
                          Expanded(
                            child: Column(
                              crossAxisAlignment: CrossAxisAlignment.start,
                              children: [
                                Text(
                                  ch.label,
                                  style: const TextStyle(
                                    fontSize: 13,
                                    fontWeight: FontWeight.w900,
                                    color: EndfieldColors.ink,
                                  ),
                                ),
                                const SizedBox(height: 3),
                                Text(
                                  ch.description,
                                  style: const TextStyle(
                                    fontSize: 10.5,
                                    color: EndfieldColors.textBody,
                                    height: 1.32,
                                  ),
                                ),
                              ],
                            ),
                          ),
                        ],
                      ),
                    );
                  },
                ),
              ),
            ],
          ),
        ),
      ],
    );
  }

  (CardSuit, CardRank) _specimenSpecFor(CardEnchantment ench) {
    return switch (ench) {
      CardEnchantment.multicolor => (CardSuit.heart, CardRank.ace),
      CardEnchantment.retrospect => (CardSuit.spade, CardRank.seven),
      CardEnchantment.gold => (CardSuit.diamond, CardRank.ten),
      CardEnchantment.kingdom => (CardSuit.club, CardRank.king),
      CardEnchantment.ember => (CardSuit.heart, CardRank.seven),
    };
  }

  List<String> _emberTierSentences(int tier) {
    return switch (tier.clamp(1, 3)) {
      1 => const [
        '本轮点数上限 -1。',
        '未爆牌时获得 2 巫术金块，并升为 2 阶随机传给其他玩家；爆牌则原地销毁。',
        '整轮未触发时，轮末原地熄灭。',
      ],
      2 => const [
        '本轮点数上限 -3。',
        '未爆牌时获得 3 巫术金块与 3 额外点数，并升为 3 阶随机传给其他玩家；爆牌则其余存活玩家各获得 1 巫术金块。',
        '整轮未触发时，轮末降为 1 阶随机漂移给其他玩家。',
      ],
      _ => const [
        '本轮点数上限 -5。',
        '未爆牌时完成拆弹，获得 4 巫术金块与 8 额外点数并销毁；爆牌则其余存活玩家各获得 2 巫术金块。',
        '整轮未触发时，轮末降为 2 阶随机漂移给其他玩家。',
      ],
    };
  }

  Widget _buildEnchantmentSpecimenTray({
    required CardEnchantment ench,
    required PlayingCard sampleCard,
  }) {
    return Container(
      width: double.infinity,
      decoration: BoxDecoration(
        color: EndfieldColors.bgCanvas,
        border: Border.all(color: EndfieldColors.border),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Padding(
            padding: const EdgeInsets.fromLTRB(6, 4, 6, 2),
            child: Text(
              'SPECIMEN // 牌面示例',
              key: ValueKey('codex_ench_specimen_header_${ench.name}'),
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
              style: const TextStyle(
                fontSize: 8,
                fontWeight: FontWeight.w900,
                color: EndfieldColors.textMuted,
                letterSpacing: 0.4,
              ),
            ),
          ),
          Expanded(
            child: Padding(
              padding: const EdgeInsets.fromLTRB(6, 2, 6, 6),
              child: LayoutBuilder(
                builder: (ctx, box) {
                  final availH = box.maxHeight;
                  final availW = box.maxWidth;
                  if (availH <= 0 || availW <= 0) {
                    return const SizedBox.shrink();
                  }
                  final cardH = math
                      .min(availH, availW / 0.71)
                      .clamp(40.0, 136.0);
                  final cardW = cardH * 0.71;
                  return Center(
                    child: FittedBox(
                      fit: BoxFit.scaleDown,
                      child: PlayingCardWidget(
                        key: ValueKey('codex_ench_specimen_${ench.name}'),
                        card: sampleCard,
                        width: cardW,
                        height: cardH,
                      ),
                    ),
                  );
                },
              ),
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildEnchantmentCardHeader(CardEnchantment ench) {
    return Row(
      crossAxisAlignment: CrossAxisAlignment.center,
      children: [
        EnchantmentIconWidget(enchantment: ench, width: 22, height: 30),
        const SizedBox(width: 7),
        Expanded(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Row(
                children: [
                  Container(
                    padding: const EdgeInsets.symmetric(
                      horizontal: 5,
                      vertical: 1.5,
                    ),
                    color: ench.isPermanent
                        ? EndfieldColors.dialDark
                        : EndfieldColors.yellow,
                    child: Text(
                      ench.isPermanent ? '永久附术' : '一次性附术',
                      style: TextStyle(
                        fontSize: 9,
                        fontWeight: FontWeight.w900,
                        color: ench.isPermanent
                            ? Colors.white
                            : EndfieldColors.ink,
                        height: 1.1,
                      ),
                    ),
                  ),
                  if (ench.isExpanded) ...[
                    const SizedBox(width: 4),
                    ReverieBadge(
                      key: ValueKey('codex_ench_reverie_${ench.name}'),
                      fontSize: 8.5,
                      horizontalPadding: 4.5,
                      verticalPadding: 1.5,
                    ),
                  ],
                ],
              ),
              const SizedBox(height: 2),
              Text(
                '附术 · ${ench.label}',
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style: const TextStyle(
                  fontSize: 14.5,
                  fontWeight: FontWeight.w900,
                  color: EndfieldColors.ink,
                  height: 1.15,
                ),
              ),
            ],
          ),
        ),
      ],
    );
  }

  Widget _buildEmberArchiveCard({
    required PlayingCard sampleCard,
    required bool isCompactWidth,
    required bool isCompactHeight,
  }) {
    final activeColor = EndfieldColors.emberTierColor(_previewEmberTier);
    final sentences = _emberTierSentences(_previewEmberTier);
    final cardWidth = isCompactWidth ? 336.0 : 360.0;

    return SizedBox(
      key: const ValueKey('codex_ench_card_ember'),
      width: cardWidth,
      child: ChamferPanel(
        elevated: true,
        color: Colors.white,
        borderColor: EndfieldColors.ink,
        accentStripeColor: activeColor,
        padding: EdgeInsets.fromLTRB(
          12,
          isCompactHeight ? 8 : 10,
          10,
          isCompactHeight ? 8 : 10,
        ),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            _buildEnchantmentCardHeader(CardEnchantment.ember),
            SizedBox(height: isCompactHeight ? 5 : 6),
            const Text(
              '抽到这张牌时，该牌失去附术·火种，按当前阶数生效并流转；在牌堆顶伪装为普通卡背。',
              maxLines: 2,
              overflow: TextOverflow.ellipsis,
              style: TextStyle(
                fontSize: 10.5,
                color: EndfieldColors.textBody,
                height: 1.32,
              ),
            ),
            SizedBox(height: isCompactHeight ? 6 : 8),
            Container(height: 1, color: EndfieldColors.border),
            SizedBox(height: isCompactHeight ? 6 : 8),
            // Two-column body: Left 58% (tier toggle + clean monochrome prose box) | Right 42% (specimen)
            Expanded(
              child: Row(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  Expanded(
                    flex: 58,
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.stretch,
                      children: [
                        // Lightweight YHMX 3-segment toggle (no thick black frame)
                        SizedBox(
                          height: isCompactHeight ? 26 : 28,
                          child: Container(
                            key: const Key('codex_ember_tier_toggle'),
                            padding: const EdgeInsets.all(2),
                            decoration: BoxDecoration(
                              color: EndfieldColors.bgSubtle,
                              border: Border.all(
                                color: EndfieldColors.borderBright,
                                width: 0.9,
                              ),
                            ),
                            child: Row(
                              children: [
                                for (int t = 1; t <= 3; t++) ...[
                                  if (t > 1) const SizedBox(width: 2),
                                  Expanded(
                                    child: GestureDetector(
                                      key: ValueKey('codex_ember_tier_$t'),
                                      behavior: HitTestBehavior.opaque,
                                      onTap: () =>
                                          setState(() => _previewEmberTier = t),
                                      child: Container(
                                        alignment: Alignment.center,
                                        color: _previewEmberTier == t
                                            ? EndfieldColors.emberTierColor(t)
                                            : Colors.transparent,
                                        child: Text(
                                          '$t 阶',
                                          maxLines: 1,
                                          style: TextStyle(
                                            fontSize: 10.5,
                                            fontWeight: _previewEmberTier == t
                                                ? FontWeight.w900
                                                : FontWeight.w800,
                                            color: _previewEmberTier == t
                                                ? Colors.white
                                                : EndfieldColors.ink,
                                          ),
                                        ),
                                      ),
                                    ),
                                  ),
                                ],
                              ],
                            ),
                          ),
                        ),
                        SizedBox(height: isCompactHeight ? 6 : 8),
                        Expanded(
                          child: Container(
                            key: const Key('codex_ember_tier_stats'),
                            padding: EdgeInsets.fromLTRB(
                              10,
                              isCompactHeight ? 8 : 10,
                              10,
                              isCompactHeight ? 8 : 10,
                            ),
                            decoration: BoxDecoration(
                              color: EndfieldColors.bgPanelLight,
                              border: Border.all(color: EndfieldColors.border),
                            ),
                            child: Column(
                              crossAxisAlignment: CrossAxisAlignment.start,
                              children: [
                                Text(
                                  sentences[0],
                                  style: TextStyle(
                                    fontSize: isCompactHeight ? 10.2 : 10.8,
                                    fontWeight: FontWeight.w800,
                                    color: EndfieldColors.ink,
                                    height: 1.35,
                                  ),
                                ),
                                SizedBox(height: isCompactHeight ? 6 : 8),
                                Text(
                                  sentences[1],
                                  style: TextStyle(
                                    fontSize: isCompactHeight ? 10.0 : 10.5,
                                    color: EndfieldColors.textBody,
                                    height: 1.4,
                                  ),
                                ),
                                SizedBox(height: isCompactHeight ? 6 : 8),
                                Text(
                                  sentences[2],
                                  style: TextStyle(
                                    fontSize: isCompactHeight ? 10.0 : 10.5,
                                    color: EndfieldColors.textBody,
                                    height: 1.4,
                                  ),
                                ),
                              ],
                            ),
                          ),
                        ),
                      ],
                    ),
                  ),
                  const SizedBox(width: 9),
                  Container(width: 1, color: EndfieldColors.border),
                  const SizedBox(width: 9),
                  Expanded(
                    flex: 42,
                    child: _buildEnchantmentSpecimenTray(
                      ench: CardEnchantment.ember,
                      sampleCard: sampleCard,
                    ),
                  ),
                ],
              ),
            ),
          ],
        ),
      ),
    );
  }

  Widget _buildEnchantmentsTab(List<CardEnchantment> enchantments) {
    final screen = MediaQuery.sizeOf(context);
    final isCompactWidth = screen.width < 860;
    final isCompactHeight = screen.height < 380;

    return ListView.separated(
      key: const Key('codex_enchantment_list'),
      scrollDirection: Axis.horizontal,
      itemCount: enchantments.length,
      separatorBuilder: (_, _) => const SizedBox(width: 10),
      itemBuilder: (_, i) {
        final ench = enchantments[i];
        final color = EndfieldColors.enchantmentColor(ench);
        final spec = _specimenSpecFor(ench);
        final isEmber = ench == CardEnchantment.ember;
        final sampleCard = PlayingCard(
          id: 'codex_ench_${ench.name}',
          suit: spec.$1,
          rank: spec.$2,
          enchantment: ench,
          emberTier: isEmber ? _previewEmberTier : null,
        );

        if (isEmber) {
          return _buildEmberArchiveCard(
            sampleCard: sampleCard,
            isCompactWidth: isCompactWidth,
            isCompactHeight: isCompactHeight,
          );
        }

        // Official 4 enchantment cards: natural compact vertical flow (zero middle void)
        return SizedBox(
          key: ValueKey('codex_ench_card_${ench.name}'),
          width: 192,
          child: ChamferPanel(
            elevated: true,
            color: Colors.white,
            borderColor: EndfieldColors.ink,
            accentStripeColor: color,
            padding: EdgeInsets.fromLTRB(
              12,
              isCompactHeight ? 8 : 10,
              10,
              isCompactHeight ? 8 : 10,
            ),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                _buildEnchantmentCardHeader(ench),
                SizedBox(height: isCompactHeight ? 5 : 6),
                Text(
                  ench.description,
                  maxLines: 2,
                  overflow: TextOverflow.ellipsis,
                  style: const TextStyle(
                    fontSize: 10.5,
                    color: EndfieldColors.textBody,
                    height: 1.32,
                  ),
                ),
                SizedBox(height: isCompactHeight ? 6 : 8),
                Container(height: 1, color: EndfieldColors.border),
                SizedBox(height: isCompactHeight ? 6 : 8),
                Expanded(
                  child: _buildEnchantmentSpecimenTray(
                    ench: ench,
                    sampleCard: sampleCard,
                  ),
                ),
              ],
            ),
          ),
        );
      },
    );
  }

  Widget _buildModifiersTab(List<RoundModifierDef> modifiers) {
    if (modifiers.isEmpty) {
      return _buildEmptySourceState(
        code: 'CLASSIC // 原版模式不含异变',
        title: '原版模式不包含牌局异变条目',
        subtitle: '全部 9 条牌局异变均归属狂想扩展，可在规则设置页或联机房主面板手动开启或关闭。',
      );
    }

    return GridView.builder(
      key: const Key('codex_modifier_grid'),
      gridDelegate: const SliverGridDelegateWithMaxCrossAxisExtent(
        maxCrossAxisExtent: 320,
        mainAxisSpacing: 8,
        crossAxisSpacing: 8,
        childAspectRatio: 1.92,
      ),
      itemCount: modifiers.length,
      itemBuilder: (ctx, idx) {
        final def = modifiers[idx];
        return GestureDetector(
          key: ValueKey('codex_modifier_card_${def.id.name}'),
          onTap: () => _showModifierDetailDialog(ctx, def),
          child: Container(
            decoration: const BoxDecoration(
              color: Colors.white,
              border: Border(
                top: BorderSide(color: EndfieldColors.border),
                left: BorderSide(color: EndfieldColors.cyanInk, width: 3.5),
                right: BorderSide(color: EndfieldColors.border),
                bottom: BorderSide(
                  color: EndfieldColors.borderBright,
                  width: 1.2,
                ),
              ),
            ),
            padding: const EdgeInsets.fromLTRB(9, 8, 9, 8),
            child: Row(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                ModifierIconWidget(id: def.id, size: 36),
                const SizedBox(width: 8),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Row(
                        children: [
                          Expanded(
                            child: Text(
                              def.name,
                              maxLines: 1,
                              overflow: TextOverflow.ellipsis,
                              style: const TextStyle(
                                fontSize: 13,
                                fontWeight: FontWeight.w900,
                                color: EndfieldColors.ink,
                              ),
                            ),
                          ),
                          ReverieBadge(
                            key: ValueKey(
                              'codex_modifier_reverie_${def.id.name}',
                            ),
                            fontSize: 8.5,
                            horizontalPadding: 4,
                            verticalPadding: 1,
                          ),
                          if (def.conditionTag != null) ...[
                            const SizedBox(width: 4),
                            Container(
                              padding: const EdgeInsets.symmetric(
                                horizontal: 5,
                                vertical: 1,
                              ),
                              color: EndfieldColors.bgSubtle,
                              child: Text(
                                def.conditionTag!,
                                maxLines: 1,
                                style: const TextStyle(
                                  fontSize: 8.5,
                                  fontWeight: FontWeight.w900,
                                  color: EndfieldColors.textSecondary,
                                ),
                              ),
                            ),
                          ],
                        ],
                      ),
                      const SizedBox(height: 4),
                      Expanded(
                        child: LayoutBuilder(
                          builder: (context, constraints) {
                            const descFontSize = 10.2;
                            const descHeight = 1.28;
                            final scaledFontSize = MediaQuery.textScalerOf(
                              context,
                            ).scale(descFontSize);
                            final lineHeight = scaledFontSize * descHeight;
                            final maxLines = lineHeight > 0
                                ? (constraints.maxHeight / lineHeight)
                                      .floor()
                                      .clamp(1, 10)
                                : 5;
                            return Text(
                              def.description,
                              maxLines: maxLines,
                              overflow: TextOverflow.ellipsis,
                              strutStyle: const StrutStyle(
                                fontSize: descFontSize,
                                height: descHeight,
                                forceStrutHeight: true,
                              ),
                              style: const TextStyle(
                                fontSize: descFontSize,
                                color: EndfieldColors.textBody,
                                height: descHeight,
                              ),
                            );
                          },
                        ),
                      ),
                    ],
                  ),
                ),
              ],
            ),
          ),
        );
      },
    );
  }
}

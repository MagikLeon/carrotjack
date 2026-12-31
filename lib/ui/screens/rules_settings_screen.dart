import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';

import '../../audio/sound_service.dart';
import '../../config/app_info.dart';
import '../../engine/config/game_balance_config.dart';
import '../../engine/models/player_model.dart';
import '../../state/match_controller.dart';
import '../theme/endfield_theme.dart';
import '../widgets/preset_option_row.dart';

class RulesSettingsScreen extends ConsumerWidget {
  const RulesSettingsScreen({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final settings = ref.watch(appSettingsProvider);
    final notifier = ref.read(appSettingsProvider.notifier);
    final hostRules = ref.watch(
      matchUiMetaProvider.select((m) => m.hostRulesOverride),
    );
    final isHostManaged = hostRules != null;
    final effectiveRules = hostRules ?? settings.matchRules;
    final effectiveSpeed = effectiveRules.animationSpeed;
    final isInPointsMatch = ref.watch(
      matchControllerProvider.select(
        (state) => state?.config.isPointsFormat == true,
      ),
    );

    return Scaffold(
      body: EndfieldGridBackground(
        child: SafeArea(
          child: Padding(
            padding: const EdgeInsets.fromLTRB(16, 10, 16, 10),
            child: Column(
              children: [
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
                    const SizedBox(width: 10),
                    const YhDiagonalStripes(width: 22, height: 10),
                    const SizedBox(width: 6),
                    const Text(
                      '规则说明与系统设置 // RULES & SETTINGS',
                      style: TextStyle(
                        fontSize: 16,
                        fontWeight: FontWeight.w900,
                        color: EndfieldColors.ink,
                      ),
                    ),
                  ],
                ),
                const SizedBox(height: 10),
                Expanded(
                  child: Row(
                    children: [
                      // Left: Rules & Economy sheet
                      Expanded(
                        flex: 6,
                        child: ChamferPanel(
                          elevated: true,
                          color: Colors.white,
                          borderColor: EndfieldColors.borderBright,
                          padding: const EdgeInsets.all(14),
                          child: ListView(
                            children: const [
                              _RuleSection(
                                code: '01',
                                title: '起始牌库与计分',
                                body: '每局 4 人，开局从同一副 52 张牌中各随机分得 10 张个人牌库。2~10 为数字牌按面值计分，J/Q/K 为肖像牌均计 10 点，A 在 11/1 间自动取最优值。默认点数上限 21，手牌上限 15 张；当个人牌库为空时，在回合开始时自动停牌。',
                              ),
                              _RuleSection(
                                code: '02',
                                title: '同步博弈与结算',
                                body: '每回合全员决策抽牌或停牌（停牌后本轮不可再抽），开牌后已抽手牌实时展示在牌桌中；爆牌自动停牌并判负。全员停牌后按起始标识顺序结算祝福与额外点数并排名。',
                              ),
                              _RuleSection(
                                code: '03',
                                title: '萝卜点与巫术金块',
                                body: '开局每人初始 10 萝卜点与 3 巫术金块；第 1 名（含并列）保住萝卜点，其余人按轮次扣点：第 1 轮 -1，第 2~3 轮 -2，第 4 轮及以后 -3；归零淘汰，活到最后获胜。\n金块奖励（第 1~5 轮）：第 1 名 +6｜第 2 名 +5｜第 3/4 名 +4｜爆牌 +3；第 6 轮全档 +2，第 7 轮 +3，第 8 轮及以后 +4（第 1 名最高 +10）。',
                              ),
                              _RuleSection(
                                code: '04',
                                title: '巫术商店与首购折扣',
                                body: '首轮 3 个商品位且全为祝福，第 2 轮起扩展为 5 个商品位并混刷卡包与变化；商店生成常规祝福时，已拥有体系（除基础增益）出现概率会按右侧「商店体系偏好」提升。常规祝福最多 4 个且不可丢弃，满格后仅刷不占槽位的附加祝福、卡包与变化。\n定价：常规祝福 6 金（首购折扣 3 金）、附加祝福 10 金（折扣 6 金）、卡包 1 金、变化 2 金；刷新费阶梯递增：0 / 1 / 2 / 3（封顶）。',
                              ),
                              _RuleSection(
                                code: '05',
                                title: '定轮积分赛制（8 轮）',
                                body: '固定进行 8 轮且全程不淘汰（不扣萝卜点），第 8 轮结算后跳过商店直接决出最终排名。\n名次积分按未爆牌最终点数降序采用标准并列跳号发放：第 1 名 +4｜第 2 名 +2｜第 3 名 +1｜第 4 名 +0；爆牌席位一律 +0（全员爆牌则均不加分）。第 7、8 轮为决胜轮，名次积分翻倍（+8 / +4 / +2 / 0）。\n回血祝福（如「复生」「三位魔王」）在积分模式下无上限限制，单次触发至多转化 +1 萝卜积分（不享受决胜轮 ×2），溢出每点折算 +3 巫术金块（受「孤注一掷」约束）。\n终局破平顺序：总积分 → 单轮第 1 名胜场数 → 最高单轮未爆牌点数 → 第 8 轮未爆牌点数，四项全同则并列夺冠。',
                              ),
                              _RuleSection(
                                code: '06',
                                title: '狂想附术·火种',
                                body: '仅狂想卡池产出（全桌同时至多 2 颗、单人至多 1 颗；仅经附术牌包、随机变化、附术变化及「火种空投」入库，随机附术祝福不会产出）。牌堆顶伪装普通卡背，开轮防沉底洗入前 6 张。\n抽到火种立即消耗，按 1/2/3 阶使本轮点数上限 -1/-3/-5：防爆判定后若未爆牌，立即获赏并升阶随机传给其他无火种对手（1 阶 +2 金→2 阶；2 阶 +3 金/+3 额外点数→3 阶；3 阶极限拆弹 +4 金/+8 额外点数并销毁；传向本回合尚未翻牌的对手时跳过其即将翻开的顶牌，防同回合连环引爆）；若爆牌则原地炸膛销毁（2/3 阶炸膛使其余存活对手各 +1/+2 金）。\n轮末冷却：开轮即在手且整轮未被抽出的火种将于轮末（非终局）自动冷却——1 阶原地熄灭，2/3 阶降 1 阶随机漂移给其他无火种对手（超常态上限或无目标则熄灭）；本轮新传入的火种不参与当轮冷却。',
                              ),
                              _RuleSection(
                                code: '07',
                                title: '牌局异变（9 种全局事件）',
                                body: '开启「牌局异变」后，第 1 轮固定常规起手，第 2 轮起触发全局异变规则（单局不背靠背、尽量不重复）：定轮积分在 [R2~3]、[R4~5]、[R6~8] 区间各触发 1 次（共 3 次）；生存淘汰每间隔 1～2 轮常规局保底触发 1 次。\n含火种空投、盲盒牌桌、黄金潮汐、薄牌竞速、踩线狂欢、高压牌桌、黑桃刺客、附术狂欢、狂欢夜市共 9 种异变；切换卡池时自动联动（经典关 / 狂想开），亦可在右侧手动独立覆写。\n其中「火种空投」全桌临时超载至 3 颗（不超过存活人数），开轮优先锁领跑者前 3 张空投 2 阶或原地升 3 阶提顶，本轮传/拆火种额外 +2 金、+4 额外点数；「黄金潮汐」与「狂欢夜市」在定轮积分末轮不出现。',
                              ),
                            ],
                          ),
                        ),
                      ),
                      const SizedBox(width: 12),

                      // Right: Settings panel
                      Expanded(
                        flex: 4,
                        child: ChamferPanel(
                          elevated: true,
                          color: Colors.white,
                          borderColor: EndfieldColors.ink,
                          accentStripeColor: EndfieldColors.yellow,
                          padding: const EdgeInsets.fromLTRB(14, 8, 12, 8),
                          child: SingleChildScrollView(
                            child: Column(
                              mainAxisSize: MainAxisSize.min,
                              crossAxisAlignment: CrossAxisAlignment.start,
                              children: [
                                PresetOptionRow<MatchFormat>(
                                  title: '赛制模式',
                                  badgeText: isHostManaged ? '房主统一控制' : null,
                                  values: MatchFormat.values,
                                  selected: effectiveRules.matchFormat,
                                  labelOf: (format) => format.label,
                                  enabled: !isHostManaged,
                                  dimWhenDisabled: true,
                                  onSelected: notifier.setMatchFormat,
                                  description: isHostManaged
                                      ? '联机赛制模式由房主在大厅统一设定（当前 ${effectiveRules.matchFormat.label}）'
                                      : '${settings.matchFormat.description} · 单机修改于下局生效',
                                ),
                                const Divider(height: 6),
                                PresetOptionRow<CardPoolMode>(
                                  title: '卡池模式',
                                  badgeText: isHostManaged ? '房主统一控制' : null,
                                  values: CardPoolMode.values,
                                  selected: effectiveRules.cardPoolMode,
                                  labelOf: (mode) => mode.label,
                                  enabled: !isHostManaged,
                                  dimWhenDisabled: true,
                                  onSelected: notifier.setCardPoolMode,
                                  description: isHostManaged
                                      ? '联机卡池模式由房主在大厅统一设定（当前 ${effectiveRules.cardPoolMode.label}）'
                                      : '${settings.cardPoolMode.description} · 单机修改于下局生效',
                                ),
                                const Divider(height: 6),
                                PresetOptionRow<bool>(
                                  key: const Key(
                                    'settings_round_modifiers_row',
                                  ),
                                  title: '牌局异变',
                                  badgeText: isHostManaged ? '房主统一控制' : null,
                                  values: const [false, true],
                                  selected: effectiveRules.enableRoundModifiers,
                                  labelOf: (enabled) => enabled ? '开启' : '关闭',
                                  enabled: !isHostManaged,
                                  dimWhenDisabled: true,
                                  onSelected: notifier.setEnableRoundModifiers,
                                  description: isHostManaged
                                      ? '联机牌局异变由房主在大厅统一设定（当前 ${effectiveRules.enableRoundModifiers ? '开启' : '关闭'}）'
                                      : effectiveRules.enableRoundModifiers
                                      ? '第 2 轮起触发 9 种全局异变（积分 3 次 / 生存 1～2 轮间隔）'
                                      : '关闭牌局异变（切狂想自动开启，可覆写） · 下局生效',
                                ),
                                const Divider(height: 6),
                                PresetOptionRow<AiDifficulty>(
                                  title: 'AI 对手难度',
                                  badgeText: isHostManaged ? '房主统一控制' : null,
                                  values: AiDifficulty.values,
                                  selected: effectiveRules.aiDifficulty,
                                  labelOf: (d) => d.label,
                                  enabled: !isHostManaged,
                                  dimWhenDisabled: true,
                                  onSelected: notifier.setDifficulty,
                                  description: isHostManaged
                                      ? '联机对局中 AI 难度由房主在房间大厅统一设定'
                                      : settings.aiDifficulty.description,
                                ),
                                const Divider(height: 6),
                                PresetOptionRow<AnimationSpeed>(
                                  title: '动画速率',
                                  badgeText: isHostManaged ? '房主统一控制' : null,
                                  values: AnimationSpeed.values,
                                  selected: effectiveSpeed,
                                  labelOf: (speed) => speed.label,
                                  enabled: !isHostManaged,
                                  dimWhenDisabled: true,
                                  onSelected: notifier.setAnimationSpeed,
                                  description: isHostManaged
                                      ? '联机对局速率由房主在大厅统一设定（当前 ${effectiveSpeed.label}）'
                                      : '${settings.animationSpeed.description} · 统一调节全员发牌、翻牌、指针与效果播报速度',
                                ),
                                const Divider(height: 6),
                                PresetOptionRow<ArchetypeBoostPreset>(
                                  title: '商店体系偏好',
                                  badgeText: isHostManaged ? '房主统一控制' : null,
                                  values: ArchetypeBoostPreset.values,
                                  selected: effectiveRules.archetypeBoostPreset,
                                  labelOf: (preset) => preset.label,
                                  enabled: !isHostManaged,
                                  dimWhenDisabled: true,
                                  onSelected: notifier.setArchetypeBoostPreset,
                                  description: isHostManaged
                                      ? '联机体系偏好由房主在大厅统一设定（当前 ${effectiveRules.archetypeBoostPreset.label}）'
                                      : '${settings.archetypeBoostPreset.description} · 单机修改于下局生效',
                                ),
                                const Divider(height: 6),
                                _switchRow(
                                  title: '触觉反馈（震动）',
                                  subtitle: '抽牌、停牌、爆牌与购买触发触觉反馈',
                                  value: settings.hapticsEnabled,
                                  onChanged: notifier.setHaptics,
                                ),
                                const SizedBox(height: 2),
                                Opacity(
                                  opacity: isHostManaged ? 0.45 : 1.0,
                                  child: _switchRow(
                                    title: isHostManaged
                                        ? 'AI 极速演算（仅单机生效）'
                                        : 'AI 极速演算',
                                    subtitle: isHostManaged
                                        ? '联机时 AI 节奏由服务端统一调度'
                                        : '仅缩短 AI 决策与商店思考停顿，不影响动画速率',
                                    value: settings.fastAi,
                                    onChanged: isHostManaged
                                        ? null
                                        : notifier.setFastAi,
                                  ),
                                ),
                                const SizedBox(height: 2),
                                _switchRow(
                                  title: '音效开关',
                                  subtitle: '发牌 / 翻牌 / 金币 / 锁扣 / 祝福触发 / 爆牌警示音效',
                                  value: settings.sfxEnabled,
                                  onChanged: notifier.setSfx,
                                ),
                                const SizedBox(height: 2),
                                Opacity(
                                  opacity: isInPointsMatch ? 0.45 : 1.0,
                                  child: _switchRow(
                                    title: '表盘数字血量徽章',
                                    badgeText: isInPointsMatch
                                        ? '仅生存淘汰生效'
                                        : null,
                                    subtitle: '在中心表盘各扇区左上角显示精确 ♥ 数值（仅生存淘汰模式生效，定轮积分模式常驻显示数字积分）',
                                    value: settings.showDialHpBadge,
                                    onChanged: isInPointsMatch
                                        ? null
                                        : notifier.setShowDialHpBadge,
                                  ),
                                ),
                                const Divider(height: 8),
                                _AboutProjectCard(
                                  sfxEnabled: settings.sfxEnabled,
                                ),
                              ],
                            ),
                          ),
                        ),
                      ),
                    ],
                  ),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }

  Widget _switchRow({
    required String title,
    required String subtitle,
    required bool value,
    required ValueChanged<bool>? onChanged,
    String? badgeText,
  }) {
    return Row(
      children: [
        Expanded(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Wrap(
                spacing: 6,
                runSpacing: 2,
                crossAxisAlignment: WrapCrossAlignment.center,
                children: [
                  Text(
                    title,
                    style: const TextStyle(
                      fontSize: 12.5,
                      fontWeight: FontWeight.w800,
                      color: EndfieldColors.ink,
                    ),
                  ),
                  if (badgeText != null)
                    Container(
                      padding: const EdgeInsets.symmetric(
                        horizontal: 5,
                        vertical: 1.5,
                      ),
                      color: EndfieldColors.bgSubtle,
                      child: Text(
                        badgeText,
                        style: const TextStyle(
                          fontSize: 9,
                          fontWeight: FontWeight.w900,
                          color: EndfieldColors.textSecondary,
                        ),
                      ),
                    ),
                ],
              ),
              Text(
                subtitle,
                style: const TextStyle(
                  fontSize: 10,
                  height: 1.22,
                  color: EndfieldColors.textMuted,
                ),
              ),
            ],
          ),
        ),
        SizedBox(
          height: 32,
          child: Transform.scale(
            scale: 0.86,
            alignment: Alignment.centerRight,
            child: Switch(
              value: value,
              materialTapTargetSize: MaterialTapTargetSize.shrinkWrap,
              activeThumbColor: EndfieldColors.ink,
              activeTrackColor: EndfieldColors.yellow,
              onChanged: onChanged,
            ),
          ),
        ),
      ],
    );
  }
}

class _RuleSection extends StatelessWidget {
  const _RuleSection({
    required this.code,
    required this.title,
    required this.body,
  });

  final String code;
  final String title;
  final String body;

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.only(bottom: 12),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Container(
                padding: const EdgeInsets.symmetric(horizontal: 5, vertical: 1),
                color: EndfieldColors.dialDark,
                child: Text(
                  code,
                  style: const TextStyle(
                    fontSize: 10,
                    fontWeight: FontWeight.w900,
                    color: EndfieldColors.yellow,
                  ),
                ),
              ),
              const SizedBox(width: 7),
              Text(
                title,
                style: const TextStyle(
                  fontSize: 13,
                  fontWeight: FontWeight.w900,
                  color: EndfieldColors.ink,
                ),
              ),
            ],
          ),
          const SizedBox(height: 4),
          Text(
            body,
            style: const TextStyle(
              fontSize: 11.5,
              color: EndfieldColors.textBody,
              height: 1.45,
            ),
          ),
        ],
      ),
    );
  }
}

class _AboutProjectCard extends StatelessWidget {
  const _AboutProjectCard({required this.sfxEnabled});

  final bool sfxEnabled;

  Future<void> _copyUrl(
    BuildContext context, {
    required String url,
    required String toastLabel,
  }) async {
    SoundService.instance.play(GameSfx.uiClick, enabled: sfxEnabled);
    await Clipboard.setData(ClipboardData(text: url));
    if (!context.mounted) return;
    final messenger = ScaffoldMessenger.maybeOf(context);
    if (messenger == null) return;
    messenger
      ..hideCurrentSnackBar()
      ..showSnackBar(
        SnackBar(
          behavior: SnackBarBehavior.floating,
          backgroundColor: EndfieldColors.dialSurface,
          duration: const Duration(seconds: 2),
          margin: const EdgeInsets.fromLTRB(16, 0, 16, 12),
          content: Row(
            children: [
              const Icon(
                Icons.check_circle_outline,
                size: 16,
                color: EndfieldColors.yellow,
              ),
              const SizedBox(width: 8),
              Expanded(
                child: Text(
                  '$toastLabel：$url',
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: const TextStyle(
                    fontSize: 11.5,
                    fontWeight: FontWeight.w700,
                    color: EndfieldColors.dialInk,
                  ),
                ),
              ),
            ],
          ),
        ),
      );
  }

  @override
  Widget build(BuildContext context) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Row(
          children: [
            const Text(
              '关于与开源',
              style: TextStyle(
                fontSize: 12.5,
                fontWeight: FontWeight.w800,
                color: EndfieldColors.ink,
              ),
            ),
            const Spacer(),
            Container(
              padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 1.5),
              color: EndfieldColors.ink,
              child: Text(
                AppInfo.fullVersion,
                style: const TextStyle(
                  fontSize: 10,
                  fontWeight: FontWeight.w900,
                  color: EndfieldColors.yellow,
                  letterSpacing: 0.4,
                ),
              ),
            ),
          ],
        ),
        const SizedBox(height: 3),
        Container(
          width: double.infinity,
          padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 4),
          decoration: BoxDecoration(
            color: EndfieldColors.bgPanelLight,
            border: Border.all(color: EndfieldColors.borderBright),
          ),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Row(
                children: [
                  const Icon(
                    Icons.code_rounded,
                    size: 13,
                    color: EndfieldColors.textSecondary,
                  ),
                  const SizedBox(width: 5),
                  const Expanded(
                    child: Text(
                      AppInfo.githubRepoLabel,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: TextStyle(
                        fontSize: 10.5,
                        fontWeight: FontWeight.w800,
                        color: EndfieldColors.textBody,
                      ),
                    ),
                  ),
                ],
              ),
              const SizedBox(height: 4),
              Row(
                children: [
                  Expanded(
                    child: _CopyLinkButton(
                      key: const Key('copy_github_repo_button'),
                      icon: Icons.copy_rounded,
                      label: '复制仓库',
                      onTap: () => _copyUrl(
                        context,
                        url: AppInfo.githubRepoUrl,
                        toastLabel: '已复制 GitHub 仓库链接',
                      ),
                    ),
                  ),
                  const SizedBox(width: 6),
                  Expanded(
                    child: _CopyLinkButton(
                      key: const Key('copy_github_release_button'),
                      icon: Icons.download_rounded,
                      label: '复制下载页',
                      accent: true,
                      onTap: () => _copyUrl(
                        context,
                        url: AppInfo.githubLatestReleaseUrl,
                        toastLabel: '已复制最新版下载页链接',
                      ),
                    ),
                  ),
                ],
              ),
            ],
          ),
        ),
        const SizedBox(height: 4),
        const Text(
          '非商业粉丝二创 · 作者 ${AppInfo.author}',
          style: TextStyle(fontSize: 10, color: EndfieldColors.textMuted),
        ),
      ],
    );
  }
}

class _CopyLinkButton extends StatelessWidget {
  const _CopyLinkButton({
    super.key,
    required this.icon,
    required this.label,
    required this.onTap,
    this.accent = false,
  });

  final IconData icon;
  final String label;
  final VoidCallback onTap;
  final bool accent;

  @override
  Widget build(BuildContext context) {
    final bg = accent ? EndfieldColors.ink : Colors.white;
    final fg = accent ? EndfieldColors.yellow : EndfieldColors.ink;
    final border = accent ? EndfieldColors.ink : EndfieldColors.borderBright;

    return GestureDetector(
      onTap: onTap,
      child: Container(
        padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 5),
        decoration: BoxDecoration(
          color: bg,
          border: Border.all(color: border),
        ),
        child: Row(
          mainAxisAlignment: MainAxisAlignment.center,
          children: [
            Icon(icon, size: 12, color: fg),
            const SizedBox(width: 4),
            Flexible(
              child: Text(
                label,
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style: TextStyle(
                  fontSize: 10.5,
                  fontWeight: FontWeight.w900,
                  color: fg,
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }
}

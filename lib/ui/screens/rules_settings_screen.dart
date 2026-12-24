import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';

import '../../engine/models/player_model.dart';
import '../../state/animation_timings.dart';
import '../../state/match_controller.dart';
import '../theme/endfield_theme.dart';

class RulesSettingsScreen extends ConsumerWidget {
  const RulesSettingsScreen({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final settings = ref.watch(appSettingsProvider);
    final notifier = ref.read(appSettingsProvider.notifier);
    final aiManagedByHost = ref.watch(
      matchUiMetaProvider.select((m) => m.settingsAiManagedByHost),
    );
    final roomAnimationSpeed = ref.watch(
      matchUiMetaProvider.select((m) => m.animationSpeedOverride),
    );
    final effectiveSpeed = roomAnimationSpeed ?? settings.animationSpeed;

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
                                body: '初始 10 萝卜点，第 1 名（含并列）保住萝卜点，其余人按轮次扣点：第 1 轮 -1，第 2~3 轮 -2，第 4 轮及以后 -3；归零淘汰，活到最后获胜。\n金块奖励（第 1~5 轮）：第 1 名 +6｜第 2 名 +5｜第 3/4 名 +4｜爆牌 +3；第 6 轮全档 +2，第 7 轮 +3，第 8 轮及以后 +4（第 1 名最高 +10）。',
                              ),
                              _RuleSection(
                                code: '04',
                                title: '巫术商店与首购折扣',
                                body: '首轮 3 个商品位且全为祝福，第 2 轮起扩展为 5 个商品位并混刷卡包与变化；商店生成常规祝福时，已拥有体系（除基础增益）出现概率会适度提升。常规祝福最多 4 个且不可丢弃，满格后仅刷不占槽位的附加祝福、卡包与变化。\n定价：常规祝福 6 金（首购折扣 3 金）、附加祝福 10 金（折扣 6 金）、卡包 1 金、变化 2 金；刷新费阶梯递增：0 / 1 / 2 / 3（封顶）。',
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
                          padding: const EdgeInsets.fromLTRB(16, 10, 14, 10),
                          child: SingleChildScrollView(
                            child: Column(
                              mainAxisSize: MainAxisSize.min,
                              crossAxisAlignment: CrossAxisAlignment.start,
                              children: [
                                Row(
                                  children: [
                                    const Text(
                                      'AI 对手难度',
                                      style: TextStyle(
                                        fontSize: 13,
                                        fontWeight: FontWeight.w900,
                                        color: EndfieldColors.ink,
                                      ),
                                    ),
                                    if (aiManagedByHost) ...[
                                      const SizedBox(width: 6),
                                      Container(
                                        padding: const EdgeInsets.symmetric(
                                          horizontal: 5,
                                          vertical: 1.5,
                                        ),
                                        color: EndfieldColors.bgSubtle,
                                        child: const Text(
                                          '仅单机生效',
                                          style: TextStyle(
                                            fontSize: 9,
                                            fontWeight: FontWeight.w900,
                                            color: EndfieldColors.textSecondary,
                                          ),
                                        ),
                                      ),
                                    ],
                                  ],
                                ),
                                const SizedBox(height: 6),
                                Opacity(
                                  opacity: aiManagedByHost ? 0.45 : 1.0,
                                  child: IgnorePointer(
                                    ignoring: aiManagedByHost,
                                    child: Row(
                                      children: [
                                        for (final d
                                            in AiDifficulty.values) ...[
                                          Expanded(
                                            child: Padding(
                                              padding:
                                                  const EdgeInsets.symmetric(
                                                    horizontal: 3,
                                                  ),
                                              child: GestureDetector(
                                                onTap: () =>
                                                    notifier.setDifficulty(d),
                                                child: Container(
                                                  padding:
                                                      const EdgeInsets.symmetric(
                                                        vertical: 5.5,
                                                      ),
                                                  alignment: Alignment.center,
                                                  decoration: BoxDecoration(
                                                    color:
                                                        settings.aiDifficulty ==
                                                            d
                                                        ? EndfieldColors.yellow
                                                        : EndfieldColors
                                                              .bgSubtle,
                                                    border: Border.all(
                                                      color:
                                                          settings.aiDifficulty ==
                                                              d
                                                          ? EndfieldColors.ink
                                                          : EndfieldColors
                                                                .border,
                                                    ),
                                                  ),
                                                  child: Text(
                                                    d.label,
                                                    style: const TextStyle(
                                                      fontSize: 12,
                                                      fontWeight:
                                                          FontWeight.w900,
                                                      color: EndfieldColors.ink,
                                                    ),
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
                                const SizedBox(height: 4),
                                Text(
                                  aiManagedByHost
                                      ? '联机对局中 AI 难度由房主在房间大厅统一设定'
                                      : settings.aiDifficulty.description,
                                  style: const TextStyle(
                                    fontSize: 10.5,
                                    color: EndfieldColors.textSecondary,
                                  ),
                                ),
                                const Divider(height: 14),
                                Row(
                                  children: [
                                    const Text(
                                      '动画速率',
                                      style: TextStyle(
                                        fontSize: 13,
                                        fontWeight: FontWeight.w900,
                                        color: EndfieldColors.ink,
                                      ),
                                    ),
                                    if (aiManagedByHost) ...[
                                      const SizedBox(width: 6),
                                      Container(
                                        padding: const EdgeInsets.symmetric(
                                          horizontal: 5,
                                          vertical: 1.5,
                                        ),
                                        color: EndfieldColors.bgSubtle,
                                        child: const Text(
                                          '房主统一控制',
                                          style: TextStyle(
                                            fontSize: 9,
                                            fontWeight: FontWeight.w900,
                                            color: EndfieldColors.textSecondary,
                                          ),
                                        ),
                                      ),
                                    ],
                                  ],
                                ),
                                const SizedBox(height: 6),
                                Opacity(
                                  opacity: aiManagedByHost ? 0.45 : 1.0,
                                  child: IgnorePointer(
                                    ignoring: aiManagedByHost,
                                    child: Row(
                                      children: [
                                        for (final speed
                                            in AnimationSpeed.values) ...[
                                          Expanded(
                                            child: Padding(
                                              padding:
                                                  const EdgeInsets.symmetric(
                                                    horizontal: 3,
                                                  ),
                                              child: GestureDetector(
                                                onTap: () => notifier
                                                    .setAnimationSpeed(speed),
                                                child: Container(
                                                  padding:
                                                      const EdgeInsets.symmetric(
                                                        vertical: 5.5,
                                                      ),
                                                  alignment: Alignment.center,
                                                  decoration: BoxDecoration(
                                                    color:
                                                        effectiveSpeed == speed
                                                            ? EndfieldColors
                                                                  .yellow
                                                            : EndfieldColors
                                                                  .bgSubtle,
                                                    border: Border.all(
                                                      color:
                                                          effectiveSpeed ==
                                                                  speed
                                                              ? EndfieldColors
                                                                    .ink
                                                              : EndfieldColors
                                                                    .border,
                                                    ),
                                                  ),
                                                  child: Text(
                                                    speed.label,
                                                    style: const TextStyle(
                                                      fontSize: 12,
                                                      fontWeight:
                                                          FontWeight.w900,
                                                      color: EndfieldColors.ink,
                                                    ),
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
                                const SizedBox(height: 4),
                                Text(
                                  aiManagedByHost
                                      ? '联机对局速率由房主在大厅统一设定（当前 ${effectiveSpeed.label}）'
                                      : '${settings.animationSpeed.description} · 统一调节全员发牌、翻牌、指针与效果播报速度',
                                  style: const TextStyle(
                                    fontSize: 10.5,
                                    color: EndfieldColors.textSecondary,
                                  ),
                                ),
                                const Divider(height: 14),
                                _switchRow(
                                  title: '触觉反馈（震动）',
                                  subtitle: '抽牌、停牌、爆牌与购买触发触觉反馈',
                                  value: settings.hapticsEnabled,
                                  onChanged: notifier.setHaptics,
                                ),
                                const SizedBox(height: 4),
                                Opacity(
                                  opacity: aiManagedByHost ? 0.45 : 1.0,
                                  child: _switchRow(
                                    title: aiManagedByHost
                                        ? 'AI 极速演算（仅单机生效）'
                                        : 'AI 极速演算',
                                    subtitle: aiManagedByHost
                                        ? '联机时 AI 节奏由服务端统一调度'
                                        : '仅缩短 AI 决策与商店思考停顿，不影响动画速率',
                                    value: settings.fastAi,
                                    onChanged: aiManagedByHost
                                        ? null
                                        : notifier.setFastAi,
                                  ),
                                ),
                                const SizedBox(height: 4),
                                _switchRow(
                                  title: '音效开关',
                                  subtitle: '发牌 / 翻牌 / 金币 / 锁扣 / 祝福触发 / 爆牌警示音效',
                                  value: settings.sfxEnabled,
                                  onChanged: notifier.setSfx,
                                ),
                                const SizedBox(height: 4),
                                _switchRow(
                                  title: '表盘数字血量徽章',
                                  subtitle: '在中心表盘各扇区左上角显示精确 ♥ 数值（关闭时保留 10 格弧形血槽）',
                                  value: settings.showDialHpBadge,
                                  onChanged: notifier.setShowDialHpBadge,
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
  }) {
    return Row(
      children: [
        Expanded(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(
                title,
                style: const TextStyle(
                  fontSize: 12.5,
                  fontWeight: FontWeight.w800,
                  color: EndfieldColors.ink,
                ),
              ),
              Text(
                subtitle,
                style: const TextStyle(
                  fontSize: 10.5,
                  color: EndfieldColors.textMuted,
                ),
              ),
            ],
          ),
        ),
        Switch(
          value: value,
          activeThumbColor: EndfieldColors.ink,
          activeTrackColor: EndfieldColors.yellow,
          onChanged: onChanged,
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

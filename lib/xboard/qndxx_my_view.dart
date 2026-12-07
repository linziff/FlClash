import 'dart:async';
import 'dart:convert';

import 'package:fl_clash/common/common.dart';
import 'package:fl_clash/enum/enum.dart';
import 'package:fl_clash/providers/providers.dart';
import 'package:fl_clash/xboard/qndxx_config_service.dart';
import 'package:fl_clash/xboard/qndxx_login_dialog.dart';
import 'package:fl_clash/xboard/qndxx_remote_status_service.dart';
import 'package:fl_clash/xboard/qndxx_xboard_service.dart';
import 'package:fl_clash/xboard/qndxx_update_view.dart';
import 'package:fl_clash/ui/scaffold/scaffold.dart' as qndxx_ui;
import 'package:flutter/material.dart';
import 'package:crypto/crypto.dart';
import 'package:qr_flutter/qr_flutter.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:prism_ui/prism_ui.dart'
    hide
        ButtonStyle,
        AlertDialog,
        Card,
        ColorScheme,
        Colors,
        Divider,
        FilledButton,
        IconButton,
        InputDecoration,
        LinearProgressIndicator,
        OutlinedButton,
        SelectableText,
        TextButton,
        TextField,
        Theme;
import 'package:prism_ui/theme_data.dart' as prism;

/// Fresh, self-contained implementation of the QNDXX account tab.
/// It deliberately has no nested Scaffold, Navigator, modal host, or tab shell.
class QndxxMyView extends ConsumerStatefulWidget {
  const QndxxMyView({super.key});

  @override
  ConsumerState<QndxxMyView> createState() => _QndxxMyViewState();
}

class _QndxxMyViewState extends ConsumerState<QndxxMyView> {
  final _service = QndxxXboardService.instance;
  bool _loading = true;
  bool _signedIn = false;
  bool _loggingOut = false;
  bool _initialRefreshStarted = false;
  String? _error;
  Map<String, dynamic> _account = const {};
  Map<String, dynamic> _subscription = const {};
  Map<String, dynamic> _invite = const {};
  List<Map<String, dynamic>> _codes = const [];
  List<Map<String, dynamic>> _commissions = const [];
  late prism.ColorScheme _activeColors;

  @override
  void initState() {
    super.initState();
    if (ref.read(shownPageLabelProvider) == PageLabel.account) {
      _startInitialRefresh();
    }
    ref.listenManual(shownPageLabelProvider, (previous, next) {
      if (next == PageLabel.account) _startInitialRefresh();
    });
  }

  void _startInitialRefresh() {
    if (_initialRefreshStarted) return;
    _initialRefreshStarted = true;
    unawaited(_refresh());
  }

  Future<void> _refresh() async {
    if (_loading && _signedIn) return;
    setState(() {
      _loading = true;
      _error = null;
    });
    try {
      await QndxxConfigService.instance
          .initialize(refreshRemote: false)
          .timeout(const Duration(seconds: 10));
      await _service.restoreSession().timeout(const Duration(seconds: 8));
      final account = await _service.getAccountInfo().timeout(
        const Duration(seconds: 15),
      );
      final results = await Future.wait<dynamic>([
        _service.getSubscriptionInfo().timeout(const Duration(seconds: 12)),
        _service.getInviteInfo().timeout(const Duration(seconds: 12)),
        _service.getCommissionDetails().timeout(const Duration(seconds: 12)),
      ]);
      var invite = results[1] as Map<String, dynamic>;
      var rawCodes = invite['codes'];
      if (rawCodes is! List || rawCodes.isEmpty) {
        try {
          final generatedCode = await _service.generateInviteCode().timeout(
            const Duration(seconds: 12),
          );
          invite = await _service.getInviteInfo().timeout(
            const Duration(seconds: 12),
          );
          rawCodes = invite['codes'];
          if ((rawCodes is! List || rawCodes.isEmpty) &&
              generatedCode.trim().isNotEmpty) {
            rawCodes = [
              {'code': generatedCode.trim()},
            ];
          }
        } catch (_) {}
      }
      if (!mounted) return;
      setState(() {
        _signedIn = true;
        _account = account;
        _subscription = results[0] as Map<String, dynamic>;
        _invite = invite;
        _codes = rawCodes is List
            ? rawCodes
                  .whereType<Map>()
                  .map((e) => Map<String, dynamic>.from(e))
                  .toList()
            : const [];
        _commissions = results[2] as List<Map<String, dynamic>>;
      });
    } catch (error) {
      if (!mounted) return;
      setState(() {
        _signedIn = false;
        _error = error.toString();
        _account = const {};
        _subscription = const {};
        _invite = const {};
        _codes = const [];
        _commissions = const [];
      });
    } finally {
      if (mounted) setState(() => _loading = false);
    }
  }

  String _text(dynamic value, [String fallback = '—']) {
    final text = value?.toString().trim() ?? '';
    return text.isEmpty ? fallback : text;
  }

  String _date(dynamic value) {
    if (value == null || value.toString().isEmpty) return '不限时';
    final n = int.tryParse(value.toString());
    final date = n == null
        ? DateTime.tryParse(value.toString())
        : DateTime.fromMillisecondsSinceEpoch(n > 9999999999 ? n : n * 1000);
    if (date == null) return value.toString();
    final d = date.toLocal();
    return '${d.year}-${d.month.toString().padLeft(2, '0')}-${d.day.toString().padLeft(2, '0')} ${d.hour.toString().padLeft(2, '0')}:${d.minute.toString().padLeft(2, '0')}';
  }

  String _money(dynamic cents) {
    final value = num.tryParse(cents?.toString() ?? '');
    return value == null ? '—' : '¥${(value / 100).toStringAsFixed(2)}';
  }

  String _traffic(dynamic bytes) {
    final value = num.tryParse(bytes?.toString() ?? '');
    if (value == null) return '—';
    return '${(value / (1024 * 1024 * 1024)).toStringAsFixed(2)} GB';
  }

  String _inviteUrl(String code) => _service.buildInviteUrl(code);

  String? get _avatarUrl {
    final accountAvatar =
        _account['avatar_url'] ??
        _account['avatar'] ??
        _account['photo_url'] ??
        _account['photo'];
    final avatar = accountAvatar?.toString().trim() ?? '';
    final avatarUri = Uri.tryParse(avatar);
    if (avatarUri != null &&
        (avatarUri.scheme == 'https' || avatarUri.scheme == 'http') &&
        avatarUri.host.isNotEmpty) {
      return avatarUri.toString();
    }
    final email = _text(_account['email'] ?? _account['username'], '');
    if (email.isEmpty || !email.contains('@')) return null;
    final digest = md5.convert(utf8.encode(email.trim().toLowerCase()));
    return 'https://www.gravatar.com/avatar/$digest?s=240&d=identicon';
  }

  Widget _avatarFallback(prism.ColorScheme colors) =>
      Icon(Icons.person_rounded, size: 32, color: colors.onPrimaryContainer);

  String get _latestInviteCode {
    if (_codes.isEmpty) return '';
    final latest = _codes.reduce((current, candidate) {
      int order(Map<String, dynamic> value) {
        final createdAt = value['created_at']?.toString() ?? '';
        final numericTime = int.tryParse(createdAt);
        if (numericTime != null) return numericTime;
        final parsedTime = DateTime.tryParse(createdAt);
        return parsedTime?.millisecondsSinceEpoch ??
            (int.tryParse(value['id']?.toString() ?? '') ?? 0);
      }

      return order(candidate) > order(current) ? candidate : current;
    });
    return _text(latest['code'], '');
  }

  Future<void> _copyInviteUrl(String code) async {
    try {
      final url = _inviteUrl(code);
      await Clipboard.setData(ClipboardData(text: url));
      if (!mounted) return;
      dialogs.showBanner('邀请链接已复制', level: BannerLevel.success);
    } catch (error) {
      if (mounted) {
        setState(() => _error = '复制邀请链接失败：$error');
        dialogs.showBanner(
          '复制邀请链接失败，请检查邀请码和面板登录地址',
          level: BannerLevel.warning,
        );
      }
    }
  }

  Future<void> _login() async {
    await Navigator.of(context, rootNavigator: true).push<void>(
      MaterialPageRoute<void>(
        fullscreenDialog: true,
        builder: (_) => const QndxxLoginDialog(),
      ),
    );
    if (mounted) await _refresh();
  }

  Future<void> _logout() async {
    if (_loggingOut) return;
    final ok = await dialogs.showMessage(
      title: '退出登录',
      message: const TextSpan(
        text: '确定退出吗？退出后将清除本设备保存的登录信息，并删除当前青年大学习节点订阅；再次使用需要重新登录并导入订阅。',
      ),
      confirmText: '确定退出',
      destructive: true,
    );
    if (ok != true || !mounted) return;
    setState(() => _loggingOut = true);

    String? cleanupWarning;
    try {
      final boundProfileId = await _service.boundProfileId;
      // These background tasks are best-effort and must not block sign-out.
      try {
        await QndxxRemoteStatusService.instance.stop();
      } catch (_) {}
      await _service.logout().timeout(const Duration(seconds: 8));

      if (boundProfileId != null &&
          ref
              .read(profilesProvider)
              .any((profile) => profile.id == boundProfileId)) {
        try {
          await ref
              .read(profilesActionProvider.notifier)
              .deleteProfile(boundProfileId);
        } catch (error) {
          cleanupWarning = '账号已退出，但节点订阅清理失败：$error';
        }
      }

      if (!mounted) return;
      setState(() {
        _signedIn = false;
        _account = const {};
        _subscription = const {};
        _invite = const {};
        _codes = const [];
        _commissions = const [];
        _error = cleanupWarning;
      });

      // Always present the first-launch mandatory sign-in screen after logout.
      await Navigator.of(context, rootNavigator: true).push<void>(
        MaterialPageRoute<void>(
          fullscreenDialog: false,
          builder: (_) => const QndxxLoginDialog(mandatory: true),
        ),
      );
      if (mounted) {
        if (cleanupWarning != null) {
          dialogs.showBanner(cleanupWarning, level: BannerLevel.warning);
        }
        await _refresh();
      }
    } catch (error) {
      if (mounted) {
        setState(() => _error = '退出登录失败：$error');
        dialogs.showBanner('退出登录失败：$error', level: BannerLevel.error);
      }
    } finally {
      if (mounted) setState(() => _loggingOut = false);
    }
  }

  double _availableCommission() {
    final stat = _invite['stat'];
    final raw = stat is List && stat.length > 4
        ? stat[4]
        : stat is Map
        ? (stat['available_commission'] ?? stat['availableCommission'])
        : null;
    return (num.tryParse(raw?.toString() ?? '') ?? 0) / 100;
  }

  Future<void> _transferCommission() async {
    final maxAmount = _availableCommission();
    if (maxAmount <= 0) {
      setState(() => _error = '当前没有可划转的佣金');
      return;
    }
    final controller = TextEditingController(
      text: maxAmount.toStringAsFixed(2),
    );
    final amount = await showDialog<double>(
      context: context,
      builder: (dialogContext) => AlertDialog(
        title: const Text('佣金划转'),
        content: TextField(
          controller: controller,
          keyboardType: const TextInputType.numberWithOptions(decimal: true),
          decoration: InputDecoration(
            labelText: '划转金额',
            prefixText: '¥ ',
            helperText: '最多可划转 ¥${maxAmount.toStringAsFixed(2)}',
          ),
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(dialogContext),
            child: const Text('取消'),
          ),
          FilledButton(
            onPressed: () {
              final value = double.tryParse(controller.text.trim());
              if (value == null || value <= 0 || value > maxAmount) return;
              Navigator.pop(dialogContext, value);
            },
            child: const Text('确认划转'),
          ),
        ],
      ),
    );
    controller.dispose();
    if (amount == null) return;
    try {
      final ok = await _service.transferCommissionToBalance(amount);
      if (!ok) throw StateError('面板未确认佣金划转成功');
      await _refresh();
    } catch (error) {
      if (mounted) setState(() => _error = error.toString());
    }
  }

  Widget _section(String title, IconData icon, List<Widget> children) {
    final colors = _activeColors;
    return Card(
      margin: const EdgeInsets.only(bottom: 12),
      elevation: 0,
      color: colors.surfaceContainerLow,
      child: Padding(
        padding: const EdgeInsets.all(16),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Row(
              children: [
                Icon(icon, color: colors.primary),
                const SizedBox(width: 9),
                Text(
                  title,
                  style: TextStyle(
                    color: colors.onSurface,
                    fontSize: 16,
                    fontWeight: FontWeight.w700,
                  ),
                ),
              ],
            ),
            const SizedBox(height: 12),
            ...children,
          ],
        ),
      ),
    );
  }

  Widget _value(String label, String value) => Padding(
    padding: const EdgeInsets.symmetric(vertical: 7),
    child: Row(
      children: [
        Expanded(
          child: Text(
            label,
            style: TextStyle(color: _activeColors.onSurfaceVariant),
          ),
        ),
        const SizedBox(width: 12),
        Flexible(
          child: Text(
            value,
            textAlign: TextAlign.end,
            style: TextStyle(
              color: _activeColors.onSurface,
              fontWeight: FontWeight.w600,
            ),
          ),
        ),
      ],
    ),
  );

  @override
  Widget build(BuildContext context) {
    final themeMode = ref.watch(
      themeSettingProvider.select((s) => s.themeMode),
    );
    final brightness = ref.watch(currentBrightnessProvider);
    final colors = ref.watch(genColorSchemeProvider(brightness));
    _activeColors = colors;
    final plan = _subscription['plan'];
    final planName = plan is Map ? plan['name'] : _subscription['plan_name'];
    final stat = _invite['stat'];
    final invited = stat is List && stat.isNotEmpty ? stat[0].toString() : '0';
    final commission = stat is List && stat.length > 1
        ? _money(stat[1])
        : '¥0.00';
    final available = stat is List && stat.length > 4
        ? _money(stat[4])
        : '¥0.00';

    return qndxx_ui.Scaffold(
      title: '我的',
      backgroundColor: colors.surface,
      body: ListView(
        key: const PageStorageKey<String>('qndxx-my-page-v2'),
        padding: EdgeInsets.fromLTRB(
          16,
          context.contentTopPadding,
          16,
          24 + context.bottomInset + MediaQuery.viewInsetsOf(context).bottom,
        ),
        children: [
          if (_loading) ...[
            Row(
              children: [
                SizedBox(
                  width: 16,
                  height: 16,
                  child: CircularProgressIndicator(
                    strokeWidth: 2,
                    color: colors.primary,
                  ),
                ),
                const SizedBox(width: 10),
                Text(
                  '正在加载青年大学习账户信息…',
                  style: TextStyle(
                    color: colors.onSurfaceVariant,
                    fontSize: 13,
                    fontWeight: FontWeight.w500,
                  ),
                ),
              ],
            ),
            const SizedBox(height: 10),
            const LinearProgressIndicator(),
          ],
          if (_error != null)
            Card(
              color: colors.errorContainer,
              child: Padding(
                padding: const EdgeInsets.all(12),
                child: Text(
                  _error!,
                  style: TextStyle(color: colors.onErrorContainer),
                ),
              ),
            ),
          if (!_signedIn) ...[
            const SizedBox(height: 28),
            Icon(
              Icons.account_circle_outlined,
              size: 64,
              color: colors.primary,
            ),
            const SizedBox(height: 12),
            const Center(child: Text('登录青年大学习账号，管理套餐与账户服务')),
            const SizedBox(height: 18),
            FilledButton.icon(
              onPressed: _loading ? null : _login,
              icon: const Icon(Icons.login),
              label: const Text('登录账号'),
            ),
          ] else ...[
            Card(
              margin: const EdgeInsets.only(bottom: 12),
              color: colors.primaryContainer,
              elevation: 0,
              child: Padding(
                padding: const EdgeInsets.symmetric(
                  horizontal: 18,
                  vertical: 18,
                ),
                child: Row(
                  children: [
                    CircleAvatar(
                      radius: 28,
                      backgroundColor: colors.surface,
                      child: _avatarUrl == null
                          ? _avatarFallback(colors)
                          : ClipOval(
                              child: Image.network(
                                _avatarUrl!,
                                width: 56,
                                height: 56,
                                fit: BoxFit.cover,
                                errorBuilder: (_, __, ___) =>
                                    _avatarFallback(colors),
                                loadingBuilder: (context, child, progress) =>
                                    progress == null
                                    ? child
                                    : _avatarFallback(colors),
                              ),
                            ),
                    ),
                    const SizedBox(width: 14),
                    Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text(
                            '账号已登录',
                            style: TextStyle(
                              color: colors.onPrimaryContainer,
                              fontSize: 12,
                            ),
                          ),
                          const SizedBox(height: 5),
                          Text(
                            _text(_account['email'] ?? _account['username']),
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                            style: TextStyle(
                              color: colors.onPrimaryContainer,
                              fontSize: 16,
                              fontWeight: FontWeight.w700,
                            ),
                          ),
                        ],
                      ),
                    ),
                    Icon(
                      Icons.verified_rounded,
                      color: colors.onPrimaryContainer,
                    ),
                  ],
                ),
              ),
            ),
            _section('账户信息', Icons.person_outline_rounded, [
              _value('当前套餐', _text(planName, '暂未订阅')),
              _value(
                '到期时间',
                _date(
                  _subscription['expired_at'] ??
                      _subscription['expired_at_timestamp'],
                ),
              ),
              _value('流量总额', _traffic(_subscription['transfer_enable'])),
              _value('设备限制', _text(_subscription['device_limit'])),
            ]),
            _section('邀请与返利', Icons.card_giftcard_rounded, [
              _value('已邀请人数', invited),
              _value('累计佣金', commission),
              _value('可用佣金', available),
              if (_latestInviteCode.isNotEmpty) ...[
                const SizedBox(height: 8),
                Center(
                  child: Container(
                    width: 244,
                    padding: const EdgeInsets.all(16),
                    decoration: BoxDecoration(
                      color: Colors.white,
                      borderRadius: BorderRadius.circular(18),
                      border: Border.all(color: const Color(0xFFE5E7EB)),
                    ),
                    child: Column(
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        QrImageView(
                          data: _inviteUrl(_latestInviteCode),
                          version: QrVersions.auto,
                          size: 208,
                          backgroundColor: Colors.white,
                          errorCorrectionLevel: QrErrorCorrectLevel.H,
                          semanticsLabel: '最新邀请二维码',
                        ),
                        const SizedBox(height: 10),
                        const Text(
                          '扫码注册，自动填写邀请码',
                          style: TextStyle(
                            color: Color(0xFF374151),
                            fontSize: 12,
                          ),
                        ),
                      ],
                    ),
                  ),
                ),
                const SizedBox(height: 10),
                Center(
                  child: SelectableText(
                    '邀请码：$_latestInviteCode',
                    textAlign: TextAlign.center,
                  ),
                ),
                const SizedBox(height: 8),
                OutlinedButton.icon(
                  onPressed: _loading
                      ? null
                      : () => _copyInviteUrl(_latestInviteCode),
                  icon: const Icon(Icons.copy_rounded),
                  label: const Text('复制邀请链接'),
                ),
              ] else
                const Text('暂无可用邀请码，刷新账户数据后会自动获取'),
              const Divider(),
              for (final item in _commissions.take(10))
                ListTile(
                  contentPadding: EdgeInsets.zero,
                  title: Text('订单：${_text(item['trade_no'])}'),
                  subtitle: Text(
                    '佣金：${_money(item['get_amount'])} · ${_date(item['created_at'])}',
                  ),
                ),
            ]),
            _section('网站钱包', Icons.account_balance_wallet_outlined, [
              _value('钱包余额', _money(_account['balance'])),
              OutlinedButton.icon(
                onPressed: _loading ? null : _transferCommission,
                icon: const Icon(Icons.swap_horiz),
                label: const Text('佣金划转到网站钱包'),
              ),
              const SizedBox(height: 6),
              Text(
                '佣金划转后将计入网站钱包余额，可用于网站相关消费。',
                style: TextStyle(color: colors.onSurfaceVariant, fontSize: 12),
              ),
            ]),
            _section('外观设置', Icons.palette_outlined, [
              SegmentedButton<prism.ThemeMode>(
                style: ButtonStyle(
                  foregroundColor: WidgetStatePropertyAll(colors.onSurface),
                ),
                segments: [
                  ButtonSegment(
                    value: prism.ThemeMode.system,
                    label: Text(
                      '自动',
                      style: TextStyle(color: colors.onSurface),
                    ),
                    icon: Icon(
                      Icons.brightness_auto,
                      color: colors.onSurfaceVariant,
                    ),
                  ),
                  ButtonSegment(
                    value: prism.ThemeMode.light,
                    label: Text(
                      '浅色',
                      style: TextStyle(color: colors.onSurface),
                    ),
                    icon: Icon(
                      Icons.light_mode,
                      color: colors.onSurfaceVariant,
                    ),
                  ),
                  ButtonSegment(
                    value: prism.ThemeMode.dark,
                    label: Text(
                      '深色',
                      style: TextStyle(color: colors.onSurface),
                    ),
                    icon: Icon(Icons.dark_mode, color: colors.onSurfaceVariant),
                  ),
                ],
                selected: {themeMode},
                onSelectionChanged: (v) =>
                    ref.read(themeSettingProvider.notifier).value = ref
                        .read(themeSettingProvider)
                        .copyWith(themeMode: v.first),
              ),
            ]),
            _section('应用更新', Icons.system_update_alt_rounded, [
              Material(
                color: Colors.transparent,
                borderRadius: BorderRadius.circular(16),
                clipBehavior: Clip.antiAlias,
                child: InkWell(
                  borderRadius: BorderRadius.circular(16),
                  hoverColor: colors.primary.withValues(alpha: 0.08),
                  splashColor: colors.primary.withValues(alpha: 0.12),
                  highlightColor: colors.primary.withValues(alpha: 0.06),
                  onTap: () {
                    Navigator.of(context, rootNavigator: true).push(
                      MaterialPageRoute<void>(
                        builder: (_) => const QndxxUpdateView(),
                      ),
                    );
                  },
                  child: Padding(
                    padding: const EdgeInsets.symmetric(
                      horizontal: 8,
                      vertical: 12,
                    ),
                    child: Row(
                      children: [
                        CircleAvatar(
                          backgroundColor: colors.primaryContainer,
                          child: Icon(
                            Icons.system_update_alt_rounded,
                            color: colors.onPrimaryContainer,
                          ),
                        ),
                        const SizedBox(width: 12),
                        Expanded(
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              Text(
                                '检查更新',
                                style: TextStyle(
                                  color: colors.onSurface,
                                  fontWeight: FontWeight.w600,
                                ),
                              ),
                              const SizedBox(height: 3),
                              Text(
                                '查看最新版本、更新内容与安装包',
                                style: TextStyle(
                                  color: colors.onSurfaceVariant,
                                  fontSize: 12,
                                ),
                              ),
                            ],
                          ),
                        ),
                        Icon(
                          Icons.chevron_right_rounded,
                          color: colors.onSurfaceVariant,
                        ),
                      ],
                    ),
                  ),
                ),
              ),
            ]),
            _section('账户操作', Icons.settings_outlined, [
              OutlinedButton.icon(
                onPressed: _loading ? null : _refresh,
                icon: const Icon(Icons.refresh),
                label: const Text('刷新账户数据'),
              ),
              const SizedBox(height: 8),
              FilledButton.icon(
                onPressed: _loggingOut ? null : () => unawaited(_logout()),
                icon: _loggingOut
                    ? const SizedBox(
                        width: 18,
                        height: 18,
                        child: CircularProgressIndicator(strokeWidth: 2),
                      )
                    : const Icon(Icons.logout),
                label: Text(_loggingOut ? '正在退出…' : '退出登录'),
              ),
            ]),
          ],
        ],
      ),
    );
  }
}

import 'dart:async';
import 'dart:convert';

import 'package:fl_clash/common/common.dart';
import 'package:fl_clash/enum/enum.dart';
import 'package:fl_clash/providers/providers.dart';
import 'package:fl_clash/xboard/qndxx_config_service.dart';
import 'package:fl_clash/xboard/qndxx_login_dialog.dart';
import 'package:fl_clash/xboard/qndxx_xboard_service.dart';
import 'package:fl_clash/ui/scaffold/scaffold.dart' as qndxx_ui;
import 'package:flutter/material.dart';
import 'package:crypto/crypto.dart';
import 'package:qr_flutter/qr_flutter.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:prism_ui/prism_ui.dart'
    hide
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
      // Match Orange: create a code when none exists, then fetch panel data.
      if (rawCodes is! List || rawCodes.isEmpty) {
        try {
          await _service.generateInviteCode().timeout(
            const Duration(seconds: 12),
          );
          invite = await _service.getInviteInfo().timeout(
            const Duration(seconds: 12),
          );
          rawCodes = invite['codes'];
        } catch (_) {
          // Keep the account page usable if the panel cannot create a code.
        }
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

  void _showInviteQr(String code) {
    final normalizedCode = code.trim();
    if (normalizedCode.isEmpty) {
      setState(() => _error = '邀请码为空，无法生成二维码');
      return;
    }
    late final String url;
    try {
      url = _inviteUrl(normalizedCode);
    } catch (error) {
      setState(() => _error = '无法生成邀请二维码：$error');
      return;
    }
    showDialog<void>(
      context: context,
      useRootNavigator: true,
      builder: (dialogContext) => AlertDialog(
        title: const Text('邀请二维码'),
        content: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            Container(
              width: 252,
              height: 252,
              padding: const EdgeInsets.all(16),
              decoration: BoxDecoration(
                color: Colors.white,
                borderRadius: BorderRadius.circular(12),
                border: Border.all(color: const Color(0xFFE5E7EB)),
              ),
              child: QrImageView(
                data: url,
                version: QrVersions.auto,
                size: 220,
                backgroundColor: Colors.white,
                errorCorrectionLevel: QrErrorCorrectLevel.M,
                eyeStyle: const QrEyeStyle(
                  eyeShape: QrEyeShape.square,
                  color: Colors.black,
                ),
                dataModuleStyle: const QrDataModuleStyle(
                  dataModuleShape: QrDataModuleShape.square,
                  color: Colors.black,
                ),
                semanticsLabel: 'QNDXX 邀请二维码',
              ),
            ),
            const SizedBox(height: 12),
            SelectableText(url, textAlign: TextAlign.center),
          ],
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(dialogContext),
            child: const Text('关闭'),
          ),
          FilledButton.tonal(
            onPressed: () async {
              await Clipboard.setData(ClipboardData(text: url));
              if (!dialogContext.mounted) return;
              Navigator.pop(dialogContext);
              if (mounted) {
                dialogs.showBanner('邀请链接已复制', level: BannerLevel.success);
              }
            },
            child: const Text('复制链接'),
          ),
        ],
      ),
    );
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
    final navigator = Navigator.of(context, rootNavigator: true);
    final ok = await showDialog<bool>(
      context: context,
      useRootNavigator: true,
      barrierDismissible: false,
      builder: (dialogContext) => AlertDialog(
        title: const Text('退出登录'),
        content: const Text('退出后会清除本设备保存的登录凭据，不会删除本地订阅配置。'),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(dialogContext, false),
            child: const Text('取消'),
          ),
          FilledButton(
            onPressed: () => Navigator.pop(dialogContext, true),
            child: const Text('退出'),
          ),
        ],
      ),
    );
    if (ok != true || !mounted) return;
    setState(() => _loggingOut = true);
    dialogs.showBanner('正在退出登录…', level: BannerLevel.info);
    try {
      await _service.logout().timeout(const Duration(seconds: 8));
    } catch (error) {
      if (mounted) {
        setState(() => _loggingOut = false);
        dialogs.showBanner('退出登录失败：$error', level: BannerLevel.error);
      }
      return;
    }
    if (!mounted) return;
    setState(() {
      _signedIn = false;
      _account = const {};
      _subscription = const {};
      _invite = const {};
      _codes = const [];
      _commissions = const [];
    });

    // Logging out must return to the same mandatory sign-in screen used on
    // first launch, rather than leaving the user on an empty account tab.
    await navigator.push<void>(
      MaterialPageRoute<void>(
        fullscreenDialog: false,
        builder: (_) => const QndxxLoginDialog(mandatory: true),
      ),
    );

    // The login route only returns after a successful authentication.
    if (mounted) {
      setState(() => _loggingOut = false);
      await _refresh();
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

  Future<void> _makeInvite() async {
    try {
      await _service.generateInviteCode();
      if (mounted) await _refresh();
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
                  style: const TextStyle(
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
            style: const TextStyle(fontWeight: FontWeight.w600),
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
    final baseTheme = Theme.of(context);
    final pageTheme = baseTheme.copyWith(
      brightness: brightness,
      colorScheme: ColorScheme.fromSeed(
        seedColor: colors.primary,
        brightness: brightness,
      ),
      scaffoldBackgroundColor: colors.surface,
      textTheme: baseTheme.textTheme.apply(
        bodyColor: colors.onSurface,
        displayColor: colors.onSurface,
      ),
      primaryTextTheme: baseTheme.primaryTextTheme.apply(
        bodyColor: colors.onPrimary,
        displayColor: colors.onPrimary,
      ),
    );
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

    return Theme(
      data: pageTheme,
      child: qndxx_ui.Scaffold(
        title: '我的',
        backgroundColor: colors.surface,
        actions: [
          IconButton(
            tooltip: '刷新',
            onPressed: _loading ? null : _refresh,
            icon: const Icon(Icons.refresh_rounded),
          ),
        ],
        body: ListView(
          key: const PageStorageKey<String>('qndxx-my-page-v2'),
          padding: EdgeInsets.fromLTRB(
            16,
            context.sectionsTopPadding,
            16,
            96 +
                MediaQuery.paddingOf(context).bottom +
                MediaQuery.viewInsetsOf(context).bottom,
          ),
          children: [
            if (_loading) const LinearProgressIndicator(),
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
              const Center(child: Text('登录 QNDXX 账号，管理套餐与账户服务')),
              const SizedBox(height: 18),
              FilledButton.icon(
                onPressed: _loading ? null : _login,
                icon: const Icon(Icons.login),
                label: const Text('登录账号'),
              ),
            ] else ...[
              _section('账户信息', Icons.person_outline_rounded, [
                Row(
                  children: [
                    CircleAvatar(
                      radius: 30,
                      backgroundColor: colors.primaryContainer,
                      child: _avatarUrl == null
                          ? _avatarFallback(colors)
                          : ClipOval(
                              child: Image.network(
                                _avatarUrl!,
                                width: 60,
                                height: 60,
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
                          const Text('登录账号', style: TextStyle(fontSize: 12)),
                          const SizedBox(height: 4),
                          Text(
                            _text(_account['email'] ?? _account['username']),
                            maxLines: 1,
                            softWrap: false,
                            overflow: TextOverflow.ellipsis,
                            style: const TextStyle(
                              fontSize: 15,
                              fontWeight: FontWeight.w700,
                            ),
                          ),
                        ],
                      ),
                    ),
                  ],
                ),
                const Divider(height: 24),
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
                Align(
                  alignment: Alignment.centerLeft,
                  child: FilledButton.tonalIcon(
                    onPressed: _loading ? null : _makeInvite,
                    icon: const Icon(Icons.add_link),
                    label: const Text('生成邀请码'),
                  ),
                ),
                for (final code in _codes)
                  ListTile(
                    contentPadding: EdgeInsets.zero,
                    title: Text(_text(code['code'], '邀请码')),
                    subtitle: Text(
                      '访问次数：${_text(code['pv'], '0')} · ${code['status'] == true ? '有效' : '停用'}',
                    ),
                    trailing: Wrap(
                      spacing: 2,
                      children: [
                        IconButton(
                          tooltip: '查看邀请二维码',
                          icon: const Icon(Icons.qr_code_2_rounded),
                          onPressed: () =>
                              _showInviteQr(_text(code['code'], '')),
                        ),
                        IconButton(
                          tooltip: '复制邀请链接',
                          icon: const Icon(Icons.copy),
                          onPressed: () =>
                              _copyInviteUrl(_text(code['code'], '')),
                        ),
                      ],
                    ),
                  ),
                if (_codes.isEmpty) const Text('暂无邀请码'),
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
                  style: TextStyle(
                    color: colors.onSurfaceVariant,
                    fontSize: 12,
                  ),
                ),
              ]),
              _section('外观设置', Icons.palette_outlined, [
                SegmentedButton<prism.ThemeMode>(
                  segments: const [
                    ButtonSegment(
                      value: prism.ThemeMode.system,
                      label: Text('自动'),
                      icon: Icon(Icons.brightness_auto),
                    ),
                    ButtonSegment(
                      value: prism.ThemeMode.light,
                      label: Text('浅色'),
                      icon: Icon(Icons.light_mode),
                    ),
                    ButtonSegment(
                      value: prism.ThemeMode.dark,
                      label: Text('深色'),
                      icon: Icon(Icons.dark_mode),
                    ),
                  ],
                  selected: {themeMode},
                  onSelectionChanged: (v) =>
                      ref.read(themeSettingProvider.notifier).value = ref
                          .read(themeSettingProvider)
                          .copyWith(themeMode: v.first),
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
                  onPressed: _loggingOut ? null : _logout,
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
      ),
    );
  }
}

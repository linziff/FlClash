import 'package:fl_clash/common/common.dart';
import 'package:fl_clash/common/package.dart';
import 'package:fl_clash/state.dart';
import 'package:fl_clash/providers/providers.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:fl_clash/xboard/qndxx_xboard_service.dart';
import 'package:flutter/material.dart';
import 'package:flutter_markdown/flutter_markdown.dart';

/// Dedicated, theme-aware update page opened from the QNDXX account tab.
class QndxxUpdateView extends ConsumerStatefulWidget {
  const QndxxUpdateView({super.key});

  @override
  ConsumerState<QndxxUpdateView> createState() => _QndxxUpdateViewState();
}

class _QndxxUpdateViewState extends ConsumerState<QndxxUpdateView> {
  bool _checking = false;
  bool _checked = false;
  String? _error;
  Map<String, dynamic>? _update;

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addPostFrameCallback((_) => _checkUpdate());
  }

  Future<void> _checkUpdate() async {
    if (_checking) return;
    setState(() {
      _checking = true;
      _error = null;
    });
    try {
      final result = await QndxxXboardService.instance.checkForUpdates();
      if (!mounted) return;
      setState(() {
        _update = result;
        _checked = true;
      });
    } catch (error) {
      if (!mounted) return;
      setState(() {
        _error = error.toString();
        _checked = true;
      });
    } finally {
      if (mounted) setState(() => _checking = false);
    }
  }

  Future<void> _openDownload() async {
    final url = _update?['updateUrl']?.toString() ?? '';
    if (url.isEmpty) return;
    await dialogs.openUrl(url);
  }

  @override
  Widget build(BuildContext context) {
    // Use the same effective theme as the account page. The update route
    // is pushed on the root navigator, so apply an explicit Material theme.
    final brightness = ref.watch(currentBrightnessProvider);
    final appColors = ref.watch(genColorSchemeProvider(brightness));
    final updateTheme = ThemeData(
      brightness: brightness,
      colorScheme:
          ColorScheme.fromSeed(
            seedColor: appColors.primary,
            brightness: brightness,
          ).copyWith(
            primary: appColors.primary,
            surface: appColors.surface,
            onSurface: appColors.onSurface,
            surfaceContainerLow: appColors.surfaceContainerLow,
            onSurfaceVariant: appColors.onSurfaceVariant,
            primaryContainer: appColors.primaryContainer,
            onPrimaryContainer: appColors.onPrimaryContainer,
            secondaryContainer: appColors.secondaryContainer,
            onSecondaryContainer: appColors.onSecondaryContainer,
            error: appColors.error,
            errorContainer: appColors.errorContainer,
            onErrorContainer: appColors.onErrorContainer,
            tertiary: appColors.tertiary,
          ),
    );
    final theme = updateTheme;
    final colors = updateTheme.colorScheme;
    final currentVersion = qndxxFullVersion(globalState.packageInfo);
    final latestVersion = _update?['latestVersion']?.toString() ?? '';
    final hasUpdate = _update?['hasUpdate'] == true;
    final downloadUrl = _update?['updateUrl']?.toString() ?? '';
    final assetAvailable = _update?['assetAvailable'] != false;
    final platform = _update?['platform']?.toString() ?? '';
    final architecture = _update?['architecture']?.toString() ?? '';
    final releaseNotes = _update?['releaseNotes']?.toString().trim() ?? '';
    final statusColor = _error != null
        ? colors.error
        : hasUpdate
        ? colors.primary
        : colors.tertiary;

    return Theme(
      data: updateTheme,
      child: Scaffold(
        backgroundColor: colors.surface,
        appBar: AppBar(
          automaticallyImplyLeading: false,
          leading: IconButton(
            tooltip: '返回',
            icon: const Icon(Icons.arrow_back_rounded),
            onPressed: () {
              final navigator = Navigator.of(context, rootNavigator: true);
              if (navigator.canPop()) navigator.pop();
            },
          ),
          title: const Text('检查更新'),
          backgroundColor: colors.surface,
          surfaceTintColor: Colors.transparent,
        ),
        body: ListView(
          padding: const EdgeInsets.fromLTRB(18, 18, 18, 32),
          children: [
            Card(
              elevation: 0,
              color: colors.surfaceContainerLow,
              shape: RoundedRectangleBorder(
                borderRadius: BorderRadius.circular(24),
              ),
              child: Padding(
                padding: const EdgeInsets.fromLTRB(22, 28, 22, 24),
                child: Column(
                  children: [
                    Container(
                      width: 76,
                      height: 76,
                      decoration: BoxDecoration(
                        color: colors.primaryContainer,
                        borderRadius: BorderRadius.circular(22),
                      ),
                      alignment: Alignment.center,
                      child: Icon(
                        Icons.system_update_alt_rounded,
                        size: 40,
                        color: colors.onPrimaryContainer,
                      ),
                    ),
                    const SizedBox(height: 18),
                    Text(
                      '青年大学习',
                      style: theme.textTheme.titleLarge?.copyWith(
                        fontWeight: FontWeight.w800,
                        color: colors.onSurface,
                      ),
                    ),
                    const SizedBox(height: 6),
                    Text(
                      '当前版本  $currentVersion',
                      style: theme.textTheme.bodyMedium?.copyWith(
                        color: colors.onSurfaceVariant,
                      ),
                    ),
                    const SizedBox(height: 22),
                    if (_checking) ...[
                      const SizedBox(
                        width: 24,
                        height: 24,
                        child: CircularProgressIndicator(strokeWidth: 2.5),
                      ),
                      const SizedBox(height: 12),
                      Text(
                        '正在检查更新…',
                        style: theme.textTheme.bodyMedium?.copyWith(
                          color: colors.onSurfaceVariant,
                        ),
                      ),
                    ] else ...[
                      Icon(
                        _error != null
                            ? Icons.cloud_off_rounded
                            : hasUpdate
                            ? Icons.new_releases_rounded
                            : Icons.check_circle_rounded,
                        color: statusColor,
                        size: 30,
                      ),
                      const SizedBox(height: 8),
                      Text(
                        _error != null
                            ? '检查更新失败'
                            : hasUpdate
                            ? '发现新版本 $latestVersion'
                            : _checked
                            ? '已经是最新版本'
                            : '准备检查更新',
                        style: theme.textTheme.titleMedium?.copyWith(
                          color: statusColor,
                          fontWeight: FontWeight.w700,
                        ),
                      ),
                    ],
                    const SizedBox(height: 20),
                    SizedBox(
                      width: double.infinity,
                      child: FilledButton.icon(
                        onPressed: _checking ? null : _checkUpdate,
                        icon: Icon(
                          _checking
                              ? Icons.hourglass_top
                              : Icons.refresh_rounded,
                        ),
                        label: Text(_checking ? '正在检查…' : '立即检查'),
                      ),
                    ),
                    if (hasUpdate &&
                        downloadUrl.isNotEmpty &&
                        assetAvailable) ...[
                      const SizedBox(height: 10),
                      SizedBox(
                        width: double.infinity,
                        child: FilledButton.tonalIcon(
                          onPressed: _openDownload,
                          icon: const Icon(Icons.download_rounded),
                          label: const Text('前往下载新版本'),
                        ),
                      ),
                    ],
                  ],
                ),
              ),
            ),
            if (_error != null) ...[
              const SizedBox(height: 14),
              _InfoCard(
                icon: Icons.error_outline_rounded,
                title: '暂时无法连接更新服务',
                message: _error!,
                color: colors.errorContainer,
                foreground: colors.onErrorContainer,
              ),
            ],
            if (hasUpdate && !assetAvailable) ...[
              const SizedBox(height: 14),
              _InfoCard(
                icon: Icons.info_outline_rounded,
                title: '当前设备暂无匹配安装包',
                message:
                    '设备平台：$platform\n设备架构：$architecture\n请打开更新中心，手动选择适合此设备的安装包。',
                color: colors.secondaryContainer,
                foreground: colors.onSecondaryContainer,
              ),
            ],
            if (hasUpdate && releaseNotes.isNotEmpty) ...[
              const SizedBox(height: 14),
              _InfoCard(
                icon: Icons.notes_rounded,
                title: '更新内容',
                message: releaseNotes,
                color: colors.surfaceContainerLow,
                foreground: colors.onSurface,
                renderMarkdown: true,
              ),
            ],
            const SizedBox(height: 14),
            Card(
              elevation: 0,
              color: colors.surfaceContainerLow,
              shape: RoundedRectangleBorder(
                borderRadius: BorderRadius.circular(18),
              ),
              child: Padding(
                padding: const EdgeInsets.all(16),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      '版本信息',
                      style: theme.textTheme.titleSmall?.copyWith(
                        color: colors.onSurface,
                        fontWeight: FontWeight.w700,
                      ),
                    ),
                    const SizedBox(height: 12),
                    _VersionRow(label: '当前版本', value: currentVersion),
                    if (latestVersion.isNotEmpty)
                      _VersionRow(label: '最新版本', value: latestVersion),
                    if (platform.isNotEmpty)
                      _VersionRow(
                        label: '设备平台',
                        value: '$platform / $architecture',
                      ),
                    const SizedBox(height: 8),
                    Text(
                      '更新包将通过系统浏览器打开下载页面，下载后按系统提示完成安装。',
                      style: theme.textTheme.bodySmall?.copyWith(
                        color: colors.onSurfaceVariant,
                        height: 1.5,
                      ),
                    ),
                  ],
                ),
              ),
            ),
            const SizedBox(height: 16),
            Center(
              child: Text(
                '青年大学习 · 官方更新服务',
                style: theme.textTheme.labelSmall?.copyWith(
                  color: colors.onSurfaceVariant,
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }
}

class _InfoCard extends StatelessWidget {
  const _InfoCard({
    required this.icon,
    required this.title,
    required this.message,
    required this.color,
    required this.foreground,
    this.renderMarkdown = false,
  });

  final IconData icon;
  final String title;
  final String message;
  final Color color;
  final Color foreground;
  final bool renderMarkdown;

  @override
  Widget build(BuildContext context) {
    return Card(
      elevation: 0,
      color: color,
      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(18)),
      child: Padding(
        padding: const EdgeInsets.all(16),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Row(
              children: [
                Icon(icon, color: foreground),
                const SizedBox(width: 9),
                Expanded(
                  child: Text(
                    title,
                    style: TextStyle(
                      color: foreground,
                      fontWeight: FontWeight.w700,
                    ),
                  ),
                ),
              ],
            ),
            const SizedBox(height: 10),
            if (renderMarkdown)
              MarkdownBody(
                data: message,
                selectable: true,
                onTapLink: (text, href, title) {
                  final uri = Uri.tryParse(href ?? '');
                  if (uri != null &&
                      (uri.scheme == 'https' || uri.scheme == 'http') &&
                      uri.host.isNotEmpty) {
                    dialogs.openUrl(uri.toString());
                  }
                },
                styleSheet: MarkdownStyleSheet(
                  p: TextStyle(color: foreground, height: 1.5),
                  a: TextStyle(color: Theme.of(context).colorScheme.primary),
                  strong: TextStyle(color: foreground, fontWeight: FontWeight.w700),
                ),
              )
            else
              SelectableText(
                message,
                style: TextStyle(color: foreground, height: 1.5),
              ),
          ],
        ),
      ),
    );
  }
}

class _VersionRow extends StatelessWidget {
  const _VersionRow({required this.label, required this.value});

  final String label;
  final String value;

  @override
  Widget build(BuildContext context) {
    final colors = Theme.of(context).colorScheme;
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 5),
      child: Row(
        children: [
          Expanded(
            child: Text(
              label,
              style: TextStyle(color: colors.onSurfaceVariant),
            ),
          ),
          const SizedBox(width: 12),
          Flexible(
            child: Text(
              value,
              textAlign: TextAlign.end,
              style: TextStyle(
                color: colors.onSurface,
                fontWeight: FontWeight.w600,
              ),
            ),
          ),
        ],
      ),
    );
  }
}

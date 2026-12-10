import 'dart:async';

import 'package:fl_clash/views/dashboard/widgets/card.dart';
import 'package:fl_clash/widgets/widgets.dart' hide AlertDialog, AppBar, Colors, FilledButton, IconButton, OutlinedButton, Scaffold, VisualDensity;
import 'package:flutter/widgets.dart';
import 'package:flutter/material.dart' show AlertDialog, AppBar, Dialog, FilledButton, IconButton, Icons, IconData, OutlinedButton, VisualDensity, InkWell, Material, showDialog;
import 'package:flutter_markdown/flutter_markdown.dart';
import 'package:url_launcher/url_launcher.dart';

import '../../../xboard/qndxx_xboard_service.dart';


/// Converts the HTML subset commonly used by XBoard announcements into Markdown.
/// Keeping MarkdownBody as the renderer preserves the app's existing theme and layout.
String _announcementHtmlToMarkdown(String input) {
  var value = input;
  value = value.replaceAll(
    RegExp(r'<(script|style)\b[^>]*>[\s\S]*?</\1\s*>', caseSensitive: false),
    '',
  );
  value = value.replaceAllMapped(
    RegExp(r'<a\b([^>]*)>([\s\S]*?)</a\s*>', caseSensitive: false),
    (match) {
      final attributes = match.group(1) ?? '';
      final rawHref = RegExp(
        r'''href\s*=\s*(["'])(.*?)\1''',
        caseSensitive: false,
      ).firstMatch(attributes)?.group(2);
      final label = (match.group(2) ?? '').replaceAll(
        RegExp(r'<[^>]*>'),
        '',
      ).trim();
      if (rawHref == null || rawHref.trim().isEmpty) return label;
      final href = _decodeAnnouncementEntities(rawHref.trim());
      final uri = Uri.tryParse(href);
      if (uri == null ||
          (uri.scheme != 'https' && uri.scheme != 'http') ||
          uri.host.isEmpty) {
        return label;
      }
      final safeLabel = (label.isEmpty ? href : label)
          .replaceAll(r'\', r'\\')
          .replaceAll('[', r'\[')
          .replaceAll(']', r'\]');
      return '[$safeLabel](<$uri>)';
    },
  );
  value = value
      .replaceAll(RegExp(r'<br\s*/?>', caseSensitive: false), '\n')
      .replaceAll(RegExp(r'</(p|div|section|article|h[1-6]|blockquote)\s*>', caseSensitive: false), '\n\n')
      .replaceAll(RegExp(r'<(p|div|section|article|h[1-6])\b[^>]*>', caseSensitive: false), '')
      .replaceAll(RegExp(r'<li\b[^>]*>', caseSensitive: false), '\n- ')
      .replaceAll(RegExp(r'</li\s*>', caseSensitive: false), '\n')
      .replaceAll(RegExp(r'</(ul|ol)\s*>', caseSensitive: false), '\n')
      .replaceAll(RegExp(r'<(ul|ol)\b[^>]*>', caseSensitive: false), '\n')
      .replaceAll(RegExp(r'<(strong|b)\b[^>]*>', caseSensitive: false), '**')
      .replaceAll(RegExp(r'</(strong|b)\s*>', caseSensitive: false), '**')
      .replaceAll(RegExp(r'<(em|i)\b[^>]*>', caseSensitive: false), '*')
      .replaceAll(RegExp(r'</(em|i)\s*>', caseSensitive: false), '*')
      .replaceAll(RegExp(r'<hr\s*/?>', caseSensitive: false), '\n---\n')
      .replaceAll(RegExp(r'<[^>]*>'), '');
  value = _decodeAnnouncementEntities(value);
  value = value
      .replaceAll('\r\n', '\n')
      .replaceAll('\r', '\n')
      .replaceAll(RegExp(r'[ \t]+\n'), '\n')
      .replaceAll(RegExp(r'\n{3,}'), '\n\n')
      .trim();
  return value;
}

String _decodeAnnouncementEntities(String input) {
  const named = <String, String>{
    'amp': '&',
    'lt': '<',
    'gt': '>',
    'quot': '"',
    'apos': "'",
    'nbsp': ' ',
    'mdash': '—',
    'ndash': '–',
    'hellip': '…',
    'bull': '•',
    'copy': '©',
    'reg': '®',
  };
  return input.replaceAllMapped(
    RegExp(r'&(#x[0-9a-f]+|#\d+|[a-z]+);', caseSensitive: false),
    (match) {
      final entity = match.group(1)!;
      if (entity.startsWith('#x')) {
        final codePoint = int.tryParse(entity.substring(2), radix: 16);
        return codePoint == null ? match.group(0)! : String.fromCharCode(codePoint);
      }
      if (entity.startsWith('#')) {
        final codePoint = int.tryParse(entity.substring(1));
        return codePoint == null ? match.group(0)! : String.fromCharCode(codePoint);
      }
      return named[entity.toLowerCase()] ?? match.group(0)!;
    },
  );
}

String _noticeTitle(Map<String, dynamic> notice) =>
    (notice['title'] ?? notice['name'] ?? '平台公告').toString().trim();

String _noticeContent(Map<String, dynamic> notice) {
  String extract(dynamic value) {
    if (value == null) return '';
    if (value is String || value is num || value is bool) {
      return value.toString().trim();
    }
    if (value is Map) {
      for (final key in [
        'html', 'content', 'message', 'description', 'body', 'text', 'value',
      ]) {
        final nested = extract(value[key]);
        if (nested.isNotEmpty) return nested;
      }
      return '';
    }
    if (value is Iterable) {
      return value.map(extract).where((item) => item.isNotEmpty).join('\\n');
    }
    return '';
  }

  for (final key in [
    'content', 'message', 'description', 'body', 'text', 'html',
    'detail', 'notice', 'data',
  ]) {
    final value = extract(notice[key]);
    if (value.isNotEmpty) return value;
  }
  return '';
}

IconData _noticeIcon(Map<String, dynamic> notice) {
  final category = [
    notice['tag'],
    notice['tags'],
    notice['type'],
    notice['category'],
    notice['label'],
    notice['title'],
  ].map((value) => value?.toString() ?? '').join(' ').toLowerCase();
  if (category.contains('节点') || category.contains('node')) {
    return Icons.hub_rounded;
  }
  if (category.contains('更新') || category.contains('update')) {
    return Icons.system_update_alt_rounded;
  }
  if (category.contains('支付') || category.contains('payment')) {
    return Icons.payments_rounded;
  }
  if (category.contains('维护') || category.contains('maintenance')) {
    return Icons.build_circle_rounded;
  }
  if (category.contains('活动') || category.contains('event')) {
    return Icons.local_activity_rounded;
  }
  return Icons.campaign_rounded;
}

/// Compact, rotating announcement strip shared by desktop and mobile dashboard.
class QndxxAnnouncementBanner extends StatefulWidget {
  const QndxxAnnouncementBanner({super.key});

  @override
  State<QndxxAnnouncementBanner> createState() =>
      _QndxxAnnouncementBannerState();
}

class _QndxxAnnouncementBannerState extends State<QndxxAnnouncementBanner> {
  static final Set<String> _shownNodeAnnouncements = <String>{};
  static final Set<String> _shownPopupAnnouncements = <String>{};
  final _service = QndxxXboardService.instance;
  List<Map<String, dynamic>> _notices = const [];
  Timer? _timer;
  int _index = 0;
  bool _reloadPending = false;
  bool _loading = false;

  @override
  void initState() {
    super.initState();
    QndxxXboardService.sessionRevision.addListener(_handleSessionChanged);
    unawaited(_load());
  }

  void _handleSessionChanged() {
    if (!mounted) return;
    if (_loading) {
      _reloadPending = true;
      return;
    }
    unawaited(_load());
  }

  @override
  void dispose() {
    QndxxXboardService.sessionRevision.removeListener(_handleSessionChanged);
    _timer?.cancel();
    super.dispose();
  }

  Future<void> _load() async {
    if (_loading) {
      _reloadPending = true;
      return;
    }
    _loading = true;
    try {
      await _service.restoreSession();
      final notices = await _service.getNotices();
      if (!mounted || notices.isEmpty) return;
      setState(() => _notices = notices);
      _timer?.cancel();
      if (notices.length > 1) {
        _timer = Timer.periodic(const Duration(seconds: 5), (_) {
          if (mounted) setState(() => _index = (_index + 1) % _notices.length);
        });
      }
      final popupNotices = notices.where(_hasPopupTag).toList();
      final nodeNotices = notices
          .where((notice) => _hasNodeTag(notice) && !_hasPopupTag(notice))
          .toList();
      if (popupNotices.isNotEmpty || nodeNotices.isNotEmpty) {
        WidgetsBinding.instance.addPostFrameCallback((_) async {
          final unseenPopups = popupNotices
              .where((notice) =>
                  !_shownPopupAnnouncements.contains(_noticeKey(notice)))
              .toList();
          if (unseenPopups.isNotEmpty && mounted) {
            unseenPopups.forEach((notice) =>
                _shownPopupAnnouncements.add(_noticeKey(notice)));
            await _showPopupNotices(unseenPopups);
          }
          for (final nodeNotice in nodeNotices) {
            if (!mounted) break;
            if (_shownNodeAnnouncements.add(_noticeKey(nodeNotice))) {
              await _showNotice(nodeNotice);
            }
          }
        });
      }
    } catch (_) {
      // Announcements are optional; the dashboard remains usable offline.
    } finally {
      _loading = false;
      if (mounted && _reloadPending) {
        _reloadPending = false;
        unawaited(_load());
      }
    }
  }

  String _noticeKey(Map<String, dynamic> notice) =>
      (notice['id'] ?? notice['title'] ?? notice['content'] ?? notice.hashCode)
          .toString();

  bool _hasPopupTag(Map<String, dynamic> notice) {
    if (notice['popup'] == true ||
        notice['is_popup'] == true ||
        notice['isPopup'] == true) {
      return true;
    }
    final values = <String>[];
    void collect(dynamic value) {
      if (value is Map) {
        for (final entry in value.entries) {
          values.add(entry.key.toString());
          collect(entry.value);
        }
      } else if (value is Iterable) {
        for (final item in value) {
          collect(item);
        }
      } else if (value != null) {
        values.add(value.toString());
      }
    }

    for (final key in [
      'tag', 'tags', 'type', 'category', 'label', 'notice_type',
      'display_type', 'popup', 'is_popup', 'isPopup', 'show_type', 'style', 'title', 'name',
    ]) {
      collect(notice[key]);
    }
    // XBoard deployments represent tags inconsistently: a plain string,
    // JSON-like list, translated label, or a key/value map. Match the tag
    // token itself rather than requiring punctuation boundaries.
    return values.any((value) {
      final normalized = value.trim().toLowerCase().replaceAll('_', '-');
      return normalized.contains('弹窗') ||
          normalized.contains('popup') ||
          normalized.contains('modal') ||
          normalized.contains('fullscreen') ||
          normalized.contains('full-screen');
    });
  }

  bool _hasNodeTag(Map<String, dynamic> notice) {
    final normalizedTags = <String>[];
    void collectTags(dynamic value) {
      if (value is Map) {
        normalizedTags.addAll(value.keys.map((item) => item.toString()));
        normalizedTags.addAll(value.values.map((item) => item.toString()));
      } else if (value is Iterable) {
        for (final item in value) {
          collectTags(item);
        }
      } else if (value != null) {
        normalizedTags.add(value.toString());
      }
    }

    for (final key in ['tag', 'tags', 'type', 'category', 'label']) {
      collectTags(notice[key]);
    }
    if (normalizedTags.any((item) =>
        RegExp(
          r'(^|[,，;；|/\s])(节点|节点公告|节点线路|node)($|[,，;；|/\s])',
          caseSensitive: false,
        ).hasMatch(item.trim()))) {
      return true;
    }
    final title = notice['title']?.toString() ?? '';
    final content = _noticeContent(notice);
    final taggedText = '$title\n$content';
    return RegExp(r'^[\s【\[]*(节点|节点公告)[】\]]', multiLine: true)
            .hasMatch(taggedText) ||
        RegExp(r'(^|\s)#节点($|\s)').hasMatch(taggedText);
  }

  Future<void> _showPopupNotices(
    List<Map<String, dynamic>> notices,
  ) async {
    if (!mounted || notices.isEmpty) return;
    FocusManager.instance.primaryFocus?.unfocus();
    await showDialog<void>(
      context: context,
      useRootNavigator: true,
      barrierDismissible: false,
      builder: (_) => _QndxxFullscreenAnnouncementDialog(notices: notices),
    );
  }

  Future<void> _showNotice(Map<String, dynamic> notice) async {
    if (!mounted) return;
    FocusManager.instance.primaryFocus?.unfocus();
    await showDialog<void>(
      context: context,
      useRootNavigator: true,
      barrierDismissible: true,
      builder: (_) => _QndxxAnnouncementDialog(notice: notice),
    );
  }

  void _changeNotice(int delta) {
    if (_notices.length < 2) return;
    setState(() => _index = (_index + delta + _notices.length) % _notices.length);
  }

  @override
  Widget build(BuildContext context) {
    if (_notices.isEmpty) return const SizedBox.shrink();
    final notice = _notices[_index];
    final title = _noticeTitle(notice);
    final colors = context.colorScheme;
    return DashboardCard(
      padding: EdgeInsets.zero,
      child: Semantics(
        button: true,
        label: '公告：${title.isNotEmpty ? title : _noticeContent(notice)}',
        child: Material(
          color: const Color(0x00000000),
          child: InkWell(
            borderRadius: BorderRadius.circular(16),
            onTap: () => _hasPopupTag(notice)
                ? _showPopupNotices([notice])
                : _showNotice(notice),
            child: Padding(
              padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 9),
              child: Row(
            children: [
              DecoratedBox(
                decoration: BoxDecoration(
                  color: colors.primaryContainer,
                  borderRadius: BorderRadius.circular(12),
                ),
                child: SizedBox(
                  width: 36,
                  height: 36,
                  child: Icon(
                    _noticeIcon(notice),
                    color: colors.onPrimaryContainer,
                    size: 20,
                  ),
                ),
              ),
              const SizedBox(width: 10),
              Expanded(
                child: AnimatedSwitcher(
                    duration: const Duration(milliseconds: 250),
                    child: Text(
                      title.isNotEmpty ? title : '平台公告',
                      key: ValueKey(_noticeKey(notice)),
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: TextStyle(
                        color: colors.onSurface,
                        fontWeight: FontWeight.w700,
                        fontSize: 13,
                      ),
                    ),
                  ),
                ),
              const SizedBox(width: 4),
              Text(
                '${_index + 1}/${_notices.length}',
                style: TextStyle(
                  color: colors.onSurfaceVariant,
                  fontSize: 11,
                  fontFeatures: const [],
                ),
              ),
              IconButton(
                tooltip: '上一条公告',
                visualDensity: VisualDensity.compact,
                constraints: const BoxConstraints.tightFor(width: 34, height: 36),
                padding: EdgeInsets.zero,
                onPressed: _notices.length > 1 ? () => _changeNotice(-1) : null,
                icon: const Icon(Icons.chevron_left_rounded, size: 21),
              ),
              IconButton(
                tooltip: '下一条公告',
                visualDensity: VisualDensity.compact,
                constraints: const BoxConstraints.tightFor(width: 34, height: 36),
                padding: EdgeInsets.zero,
                onPressed: _notices.length > 1 ? () => _changeNotice(1) : null,
                icon: const Icon(Icons.chevron_right_rounded, size: 21),
              ),
            ],
              ),
            ),
          ),
        ),
      ),
    );
  }
}

class _QndxxFullscreenAnnouncementDialog extends StatefulWidget {
  const _QndxxFullscreenAnnouncementDialog({required this.notices});

  final List<Map<String, dynamic>> notices;

  @override
  State<_QndxxFullscreenAnnouncementDialog> createState() =>
      _QndxxFullscreenAnnouncementDialogState();
}

class _QndxxFullscreenAnnouncementDialogState
    extends State<_QndxxFullscreenAnnouncementDialog> {
  int _index = 0;

  @override
  Widget build(BuildContext context) {
    final notice = widget.notices[_index];
    final title = _noticeTitle(notice);
    final content = _announcementHtmlToMarkdown(_noticeContent(notice));
    final colors = context.colorScheme;
    final screenHeight = MediaQuery.of(context).size.height;

    // Popup-tagged announcements use the same compact modal treatment as
    // ordinary announcements and update prompts; they must never take over
    // the whole application window.
    return Dialog(
      insetPadding: const EdgeInsets.symmetric(horizontal: 24, vertical: 24),
      child: ConstrainedBox(
        constraints: BoxConstraints(
          maxWidth: 560,
          maxHeight: screenHeight * 0.78,
        ),
        child: Padding(
          padding: const EdgeInsets.fromLTRB(22, 18, 22, 16),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Row(
                children: [
                  Expanded(
                    child: Text(
                      title.isEmpty ? '平台公告' : title,
                      maxLines: 2,
                      overflow: TextOverflow.ellipsis,
                      style: Theme.of(context).textTheme.titleLarge?.copyWith(
                            color: colors.onSurface,
                            fontWeight: FontWeight.w700,
                          ),
                    ),
                  ),
                  IconButton(
                    tooltip: '关闭公告',
                    onPressed: () => Navigator.of(context).pop(),
                    icon: const Icon(Icons.close_rounded),
                  ),
                ],
              ),
              const SizedBox(height: 8),
              Flexible(
                fit: FlexFit.loose,
                child: SingleChildScrollView(
                  padding: const EdgeInsets.only(bottom: 8),
                  child: MarkdownBody(
                    data: content.isEmpty ? '暂无公告内容' : content,
                    selectable: true,
                    onTapLink: (text, href, linkTitle) {
                      final uri = Uri.tryParse(href ?? '');
                      if (uri != null &&
                          (uri.scheme == 'https' || uri.scheme == 'http') &&
                          uri.host.isNotEmpty) {
                        unawaited(launchUrl(
                          uri,
                          mode: LaunchMode.externalApplication,
                        ));
                      }
                    },
                    styleSheet: MarkdownStyleSheet(
                      p: TextStyle(
                        color: colors.onSurfaceVariant,
                        height: 1.65,
                        fontSize: 14,
                      ),
                      h1: TextStyle(
                        color: colors.onSurface,
                        fontSize: 22,
                        fontWeight: FontWeight.w800,
                      ),
                      h2: TextStyle(
                        color: colors.onSurface,
                        fontSize: 19,
                        fontWeight: FontWeight.w700,
                      ),
                      h3: TextStyle(
                        color: colors.onSurface,
                        fontSize: 17,
                        fontWeight: FontWeight.w700,
                      ),
                      listBullet: TextStyle(color: colors.primary),
                      blockquoteDecoration: BoxDecoration(
                        color: colors.surfaceContainerHighest,
                        borderRadius: BorderRadius.circular(8),
                      ),
                      blockquotePadding: const EdgeInsets.all(12),
                    ),
                  ),
                ),
              ),
              const SizedBox(height: 12),
              Row(
                children: [
                  if (widget.notices.length > 1)
                    Text(
                      '${_index + 1}/${widget.notices.length}',
                      style: TextStyle(color: colors.onSurfaceVariant),
                    ),
                  const Spacer(),
                  if (widget.notices.length > 1) ...[
                    OutlinedButton.icon(
                      onPressed: _index > 0
                          ? () => setState(() => _index--)
                          : null,
                      icon: const Icon(Icons.chevron_left_rounded),
                      label: const Text('上一条'),
                    ),
                    const SizedBox(width: 8),
                    FilledButton(
                      onPressed: _index < widget.notices.length - 1
                          ? () => setState(() => _index++)
                          : () => Navigator.of(context).pop(),
                      child: Text(
                        _index < widget.notices.length - 1
                            ? '下一条'
                            : '我知道了',
                      ),
                    ),
                  ] else
                    FilledButton(
                      onPressed: () => Navigator.of(context).pop(),
                      child: const Text('我知道了'),
                    ),
                ],
              ),
            ],
          ),
        ),
      ),
    );
  }
}

class _QndxxAnnouncementDialog extends StatelessWidget {
  const _QndxxAnnouncementDialog({required this.notice});

  final Map<String, dynamic> notice;

  @override
  Widget build(BuildContext context) {
    final title = notice['title']?.toString().trim() ?? '';
    final rawContent = _noticeContent(notice);
    final content = _announcementHtmlToMarkdown(rawContent);
    final colors = context.colorScheme;
    return AlertDialog(
      title: Text(title.isNotEmpty ? title : '平台公告'),
      actions: [
        FilledButton(
          onPressed: () => Navigator.of(context).pop(),
          child: const Text('我知道了'),
        ),
      ],
      content: Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          DecoratedBox(
            decoration: BoxDecoration(
              color: colors.primaryContainer,
              borderRadius: BorderRadius.circular(12),
            ),
            child: SizedBox(
              width: 38,
              height: 38,
              child: Icon(
                Icons.campaign_rounded,
                color: colors.onPrimaryContainer,
                size: 21,
              ),
            ),
          ),
          const SizedBox(height: 12),
          ConstrainedBox(
            constraints: const BoxConstraints(maxWidth: 520, maxHeight: 440),
            child: SingleChildScrollView(
              child: MarkdownBody(
                data: content.isEmpty ? '暂无公告内容' : content,
                selectable: true,
                onTapLink: (text, href, title) {
                  final uri = Uri.tryParse(href ?? '');
                  if (uri != null &&
                      (uri.scheme == 'https' || uri.scheme == 'http') &&
                      uri.host.isNotEmpty) {
                    unawaited(launchUrl(uri, mode: LaunchMode.externalApplication).then((_) {}));
                  }
                },
                styleSheet: MarkdownStyleSheet(
                  p: TextStyle(
                    color: colors.onSurfaceVariant,
                    height: 1.6,
                    fontSize: 14,
                  ),
                  h1: TextStyle(
                    color: colors.onSurface,
                    fontSize: 21,
                    fontWeight: FontWeight.w800,
                  ),
                  h2: TextStyle(
                    color: colors.onSurface,
                    fontSize: 18,
                    fontWeight: FontWeight.w700,
                  ),
                  h3: TextStyle(
                    color: colors.onSurface,
                    fontSize: 16,
                    fontWeight: FontWeight.w700,
                  ),
                  listBullet: TextStyle(color: colors.primary),
                  blockquoteDecoration: BoxDecoration(
                    color: colors.surfaceContainerHighest,
                    borderRadius: BorderRadius.circular(8),
                  ),
                  blockquotePadding: const EdgeInsets.all(12),
                ),
              ),
            ),
          ),
        ],
      ),

    );
  }
}

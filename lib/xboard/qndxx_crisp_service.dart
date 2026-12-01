import 'dart:async';
import 'dart:io';

import 'package:flutter/services.dart';
import 'package:desktop_webview_window/desktop_webview_window.dart';
import 'package:path/path.dart' as p;
import 'package:path_provider/path_provider.dart';

import 'qndxx_config_service.dart';

/// Crisp integration: native Crisp SDK on Android and an app-owned WebView
/// window on Windows/macOS. It never falls back to an external browser.
class QndxxCrispService {
  QndxxCrispService._();

  static final QndxxCrispService instance = QndxxCrispService._();

  Webview? _desktopWindow;

  static const _androidChannel = MethodChannel('qndxx/crisp');

  String get _websiteId => QndxxConfigService.instance.crispWebsiteId;

  Future<void> open() async {
    final websiteId = _websiteId.trim();
    if (websiteId.isEmpty) {
      throw StateError('Crisp Website ID 尚未配置');
    }

    if (Platform.isAndroid) {
      await _androidChannel.invokeMethod<void>('openChat', {
        'websiteId': websiteId,
      });
      return;
    }

    if (Platform.isWindows || Platform.isMacOS) {
      final available = await WebviewWindow.isWebviewAvailable();
      if (!available) {
        throw StateError(
          Platform.isWindows
              ? '未检测到 Microsoft Edge WebView2 Runtime。请安装 WebView2 Runtime 后重试；QNDXX 不会跳转到外部浏览器。'
              : '当前 macOS 环境无法创建内嵌 WebView；QNDXX 不会跳转到外部浏览器。',
        );
      }

      await _desktopWindow?.close();
      final supportDirectory = await getApplicationSupportDirectory();
      // WebView2's default profile is created beside QNDXX.exe, which fails
      // when the app is installed under Program Files. Always use an absolute,
      // per-user LocalAppData path on Windows.
      final webviewDataPath = Platform.isWindows
          ? await _windowsWebViewDataDirectory('Crisp')
          : supportDirectory.path;
      final window = await WebviewWindow.create(
        configuration: CreateConfiguration(
          title: 'QNDXX 在线客服',
          windowWidth: 1280,
          windowHeight: 900,
          windows: WindowsWebviewOptions(
            userDataFolder: webviewDataPath,
          ),
        ),
      );
      _desktopWindow = window;
      unawaited(
        window.onClose.then((_) {
          if (identical(_desktopWindow, window)) _desktopWindow = null;
        }),
      );
      try {
        await window.launch(
          'https://go.crisp.chat/chat/embed/?website_id=$websiteId',
        );
      } catch (_) {
        _desktopWindow = null;
        await window.close();
        rethrow;
      }
      return;
    }

    throw UnsupportedError('当前平台暂不支持 QNDXX Crisp 客服');
  }

  /// Returns a writable absolute WebView2 profile directory for this user.
  /// The Windows installer may place the executable in Program Files, so the
  /// browser profile must never be resolved relative to the executable.
  Future<String> _windowsWebViewDataDirectory(String profile) async {
    final localAppData = Platform.environment['LOCALAPPDATA']?.trim();
    final baseDirectory = localAppData != null && localAppData.isNotEmpty
        ? localAppData
        : (await getApplicationSupportDirectory()).path;
    final directory = Directory(
      p.join(baseDirectory, 'QNDXX', 'WebView2', profile),
    );
    try {
      await directory.create(recursive: true);
      // Verify write access before asking the native WebView2 runtime to start.
      final probe = File(
        p.join(directory.path, '.qndxx_write_test_${DateTime.now().microsecondsSinceEpoch}'),
      );
      await probe.writeAsString('ok', flush: true);
      await probe.delete();
    } on FileSystemException catch (error) {
      throw StateError(
        '无法在当前 Windows 用户目录创建 WebView2 数据目录：${directory.path}。'
        '请检查当前用户对 LocalAppData 的读写权限。详情：${error.message}',
      );
    }
    return directory.absolute.path;
  }

  Future<void> openPayment(String url) async {
    final uri = Uri.tryParse(url);
    if (uri == null || (uri.scheme != 'https' && uri.scheme != 'http')) {
      throw const FormatException('支付地址无效');
    }
    if (!Platform.isWindows && !Platform.isMacOS) {
      throw UnsupportedError('当前平台暂不支持内嵌支付');
    }
    final available = await WebviewWindow.isWebviewAvailable();
    if (!available) throw StateError('当前设备缺少内嵌 WebView 运行环境');
    await _desktopWindow?.close();
    final supportDirectory = await getApplicationSupportDirectory();
    final webviewDataPath = Platform.isWindows
        ? await _windowsWebViewDataDirectory('Payment')
        : supportDirectory.path;
    final window = await WebviewWindow.create(
      configuration: CreateConfiguration(
        title: 'QNDXX 安全支付',
        windowWidth: 1280,
        windowHeight: 900,
        windows: WindowsWebviewOptions(
          userDataFolder: webviewDataPath,
        ),
      ),
    );
    _desktopWindow = window;
    unawaited(
      window.onClose.then((_) {
        if (identical(_desktopWindow, window)) _desktopWindow = null;
      }),
    );
    try {
      await window.launch(uri.toString());
    } catch (_) {
      _desktopWindow = null;
      await window.close();
      rethrow;
    }
  }

  Future<void> close() async {
    await _desktopWindow?.close();
    _desktopWindow = null;
  }
}

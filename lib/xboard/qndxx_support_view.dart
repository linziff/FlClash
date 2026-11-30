import 'package:fl_clash/enum/enum.dart';
import 'package:fl_clash/providers/providers.dart';
import 'package:fl_clash/widgets/widgets.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter/widgets.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:in_app_webview_flutter/flutter_inappwebview.dart';

import 'qndxx_config_service.dart';

/// Crisp is rendered in the same content viewport as the dashboard and shop.
/// The host scaffold owns the app bar, system insets and bottom dock.
class QndxxSupportView extends ConsumerStatefulWidget {
  const QndxxSupportView({super.key});

  @override
  ConsumerState<QndxxSupportView> createState() => _QndxxSupportViewState();
}

class _QndxxSupportViewState extends ConsumerState<QndxxSupportView> {
  bool _webViewActivated = false;
  InAppWebViewController? _controller;
  String? _error;
  Brightness? _lastBrightness;

  @override
  void initState() {
    super.initState();
    _webViewActivated =
        ref.read(shownPageLabelProvider) == PageLabel.customerService;
    ref.listenManual(shownPageLabelProvider, (previous, next) {
      if (next == PageLabel.customerService && !_webViewActivated && mounted) {
        setState(() => _webViewActivated = true);
      }
    });
  }

  Future<void> _applyWebTheme() async {
    final controller = _controller;
    if (controller == null) return;
    final brightness = context.colorScheme.brightness;
    final dark = brightness == Brightness.dark;
    final theme = dark ? 'dark' : 'light';
    try {
      await controller.evaluateJavascript(
        source:
            """
        (function() {
          try {
            window.\$crisp = window.\$crisp || [];
            window.\$crisp.push(['config', 'color:mode', ['$theme']]);
            var style = document.getElementById('qndxx-support-theme');
            if (!style) {
              style = document.createElement('style');
              style.id = 'qndxx-support-theme';
              document.head.appendChild(style);
            }
            style.textContent = 'html,body { color-scheme: $theme !important; background: transparent !important; }';
            document.documentElement.style.background = 'transparent';
            document.body.style.background = 'transparent';
          } catch (_) {}
        })();
      """,
      );
    } catch (_) {}
  }

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    final brightness = context.colorScheme.brightness;
    if (_lastBrightness != brightness) {
      _lastBrightness = brightness;
      WidgetsBinding.instance.addPostFrameCallback((_) => _applyWebTheme());
    }
  }

  String get _crispUrl {
    final websiteId = QndxxConfigService.instance.crispWebsiteId.trim();
    return 'https://go.crisp.chat/chat/embed/?website_id=${Uri.encodeComponent(websiteId)}';
  }

  @override
  Widget build(BuildContext context) {
    final surface = context.colorScheme.surface;
    final androidBottomInset = defaultTargetPlatform == TargetPlatform.android
        ? context.bottomInset
        : 0.0;

    // The area below the Crisp viewport is the Android system-navigation
    // inset. Keep that reserved strip pure white instead of inheriting the
    // tinted app surface; other platforms retain the theme surface.
    final pageBackground = defaultTargetPlatform == TargetPlatform.android
        ? const Color(0xFFFFFFFF)
        : surface;

    return Scaffold(
      title: '在线客服',
      backgroundColor: pageBackground,
      body: Stack(
        fit: StackFit.expand,
        children: [
          Positioned.fill(
            bottom: androidBottomInset,
            child: Padding(
              // Match the dashboard/shop content start; do not add a second
              // SafeArea because the shared scaffold already owns the app bar.
              padding: EdgeInsets.only(top: context.contentTopPadding),
              child: ColoredBox(
                color: surface,
                child: _webViewActivated
                    ? InAppWebView(
                        initialUrlRequest: URLRequest(url: WebUri(_crispUrl)),
                        initialSettings: InAppWebViewSettings(
                          transparentBackground: true,
                          javaScriptEnabled: true,
                          domStorageEnabled: true,
                          thirdPartyCookiesEnabled: true,
                          mediaPlaybackRequiresUserGesture: false,
                          supportZoom: false,
                          useHybridComposition: true,
                        ),
                        onWebViewCreated: (controller) {
                          _controller = controller;
                          WidgetsBinding.instance.addPostFrameCallback(
                            (_) => _applyWebTheme(),
                          );
                        },
                        onLoadStart: (controller, url) {
                          _applyWebTheme();
                          if (!mounted) return;
                          setState(() => _error = null);
                        },
                        onLoadStop: (controller, url) {
                          if (!mounted) return;
                          _applyWebTheme();
                        },
                        onReceivedError: (controller, request, error) {
                          if (!mounted || request.isForMainFrame != true)
                            return;
                          setState(() => _error = error.description);
                        },
                      )
                    : const SizedBox.expand(),
              ),
            ),
          ),
          if (_error != null)
            Positioned.fill(
              bottom: androidBottomInset,
              child: ColoredBox(
                color: surface,
                child: Center(
                  child: Padding(
                    padding: const EdgeInsets.all(24),
                    child: Column(
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        Text(
                          _error!,
                          textAlign: TextAlign.center,
                          style: TextStyle(
                            color: context.colorScheme.onSurface,
                          ),
                        ),
                        const SizedBox(height: 16),
                        FilledButton(
                          onPressed: () {
                            setState(() => _error = null);
                            _controller?.reload();
                          },
                          child: const Text('重新加载客服'),
                        ),
                      ],
                    ),
                  ),
                ),
              ),
            ),
        ],
      ),
    );
  }
}

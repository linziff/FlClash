import 'dart:async';
import 'dart:io';

import 'package:fl_clash/bootstrap.dart';
import 'package:fl_clash/common/common.dart';
import 'package:fl_clash/common/window.dart';
import 'package:fl_clash/enum/enum.dart';
import 'package:fl_clash/l10n/l10n.dart';
import 'package:fl_clash/manager/hotkey_manager.dart';
import 'package:fl_clash/manager/manager.dart';
import 'package:fl_clash/plugins/app.dart';
import 'package:fl_clash/providers/providers.dart';
import 'package:fl_clash/state.dart';
import 'package:fl_clash/ui/ui.dart';
import 'package:flutter/widgets.dart';
import 'package:flutter/material.dart' show MaterialPageRoute;
import 'package:flutter/material.dart' as material;
import 'package:dio/dio.dart';
import 'package:flutter_localizations/flutter_localizations.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:rust_api/rust_api.dart' show NetworkState;

import 'pages/pages.dart';
import 'xboard/qndxx_login_dialog.dart';
import 'xboard/qndxx_branding.dart';
import 'xboard/qndxx_xboard_service.dart';

Widget buildManagerStack({
  required bool isDesktop,
  required Future<void> Function(NetworkState state) onConnectivityChanged,
  Stream<ProcessSignal>? terminateSignals,
  required Widget child,
}) {
  final platformApp = isDesktop
      ? WindowHeaderContainer(child: child)
      : VpnManager(child: child);
  final state = AppStateManager(
    child: CoreManager(
      child: ConnectivityManager(
        onConnectivityChanged: onConnectivityChanged,
        child: platformApp,
      ),
    ),
  );
  final platformState = isDesktop
      ? WindowManager(
          terminateSignals: terminateSignals,
          child: TrayManager(
            child: HotKeyManager(child: ProxyManager(child: state)),
          ),
        )
      : AndroidManager(child: TileManager(child: state));
  return AppEnvManager(
    child: LocaleManager(child: ThemeManager(child: platformState)),
  );
}

class Application extends ConsumerStatefulWidget {
  const Application({super.key});

  @override
  ConsumerState<Application> createState() => ApplicationState();
}

class ApplicationState extends ConsumerState<Application> {
  Timer? _autoUpdateProfilesTaskTimer;
  bool _preHasVpn = false;
  bool _showStartupCover = true;
  final DateTime _startupCoverStartedAt = DateTime.now();
  // Windows can only watch SIGINT and SIGHUP.
  final _terminateSignals = system.isDesktop && !system.isWindows
      ? ProcessSignal.sigterm.watch()
      : null;

  @override
  void initState() {
    super.initState();
    SystemNavigator.setFrameworkHandlesBack(true);
    WidgetsBinding.instance.addPostFrameCallback((timeStamp) async {
      final navigatorContext = globalState.navigatorKey.currentContext;
      if (navigatorContext == null) {
        exit(0);
      }

      // Cover the dashboard from its first frame until core attachment and
      // the XBoard session decision are complete. A route pushed post-frame
      // exposes the dashboard briefly before the splash can appear.
      try {
        await bootstrap.attach();
      } catch (error, stack) {
        commonPrint.log(
          'QNDXX core startup failed: $error\\n$stack',
          logLevel: LogLevel.warning,
        );
        dialogs.showBanner(
          '核心启动失败，账号登录仍可继续；请检查核心日志。',
          level: BannerLevel.warning,
        );
      }

      try {
        await _ensureQndxxLogin();
      } catch (error, stack) {
        commonPrint.log(
          'QNDXX login presentation failed: $error\\n$stack',
          logLevel: LogLevel.warning,
        );
        dialogs.showBanner(
          '登录页面暂时无法打开，请从“我的”页面重新登录。',
          level: BannerLevel.warning,
        );
      } finally {
        await _dismissStartupCover();
      }

      if (!mounted) return;
      _autoUpdateProfilesTask();
      _initLink();
      if (!safeModeBuild) {
        unawaited(app?.initShortcuts());
      }
    });
  }

  Future<void> _dismissStartupCover() async {
    if (!mounted || !_showStartupCover) return;
    const minimumDuration = Duration(milliseconds: 3000);
    final elapsed = DateTime.now().difference(_startupCoverStartedAt);
    if (elapsed < minimumDuration) {
      await Future<void>.delayed(minimumDuration - elapsed);
    }
    if (!mounted || !_showStartupCover) return;
    setState(() => _showStartupCover = false);
  }

  Future<void> _ensureQndxxLogin() async {
    final service = QndxxXboardService.instance;
    var shouldPrompt = false;
    try {
      await service.restoreSession();
    } catch (_) {
      shouldPrompt = true;
    }

    if (!shouldPrompt) {
      try {
        await service.getAccountInfo();
        return;
      } on DioException catch (error) {
        final status = error.response?.statusCode;
        if (status != 401 && status != 403) {
          // Keep a saved session when the panel is temporarily unreachable.
          return;
        }
        shouldPrompt = true;
      } catch (_) {
        return;
      }
    }

    if (!shouldPrompt ||
        !mounted ||
        globalState.navigatorKey.currentContext == null) {
      return;
    }
    // Reveal the login form in the same frame that its route is pushed;
    // never expose the dashboard between startup and mandatory sign-in.
    final loginRoute = Navigator.of(
      globalState.navigatorKey.currentContext!,
    ).push<void>(
      MaterialPageRoute<void>(
        fullscreenDialog: false,
        builder: (_) => const QndxxLoginDialog(mandatory: true),
      ),
    );
    // Keep the branded cover over the login route until the minimum entrance
    // animation duration has elapsed, then reveal the login form.
    await _dismissStartupCover();
    await loginRoute;
  }

  void _initLink() {
    linkManager.initAppLinksListen((url) async {
      unawaited(window?.show());
      final message = currentAppLocalizations.createProfileFromUrlTip(url);
      final parts = message.split(url);
      final res = await dialogs.showMessage(
        title: currentAppLocalizations.addProfile,
        message: TextSpan(
          children: [
            TextSpan(text: parts.first),
            TextSpan(
              text: url,
              style: TextStyle(
                color: context.colorScheme.primary,
                decoration: TextDecoration.underline,
                decorationColor: context.colorScheme.primary,
              ),
            ),
            if (parts.length > 1) TextSpan(text: parts.last),
          ],
        ),
      );
      if (res != true) return;
      unawaited(
        ref.read(profilesActionProvider.notifier).addProfileFromLink(url),
      );
    });
  }

  void _autoUpdateProfilesTask() {
    _autoUpdateProfilesTaskTimer = Timer(const Duration(minutes: 20), () async {
      await ref.read(profilesActionProvider.notifier).autoUpdateProfiles();
      await ref.read(resourcesActionProvider.notifier).autoUpdate();
      await ref.read(mitmModulesActionProvider.notifier).autoUpdate();
      if (!mounted) {
        return;
      }
      _autoUpdateProfilesTask();
    });
  }

  Future<void> _handleConnectivityChanged(NetworkState state) async {
    commonPrint.log(
      'connectivityChanged wifi: ${state.wifi} vpn: ${state.vpn}',
    );
    unawaited(ref.read(systemActionProvider.notifier).updateLocalIp());
    final hasVpn = state.vpn;
    if (_preHasVpn == hasVpn) {
      ref.read(routeTrackerProvider.notifier).bumpHostEpoch();
      // Android's NetworkObserver tells the Core about a new network itself.
      if (system.isDesktop) {
        debouncer.call(
          FunctionTag.networkChange,
          ref.read(coreActionProvider.notifier).reportNetworkChange,
          duration: const Duration(milliseconds: 200),
        );
      }
    }
    _preHasVpn = hasVpn;
  }

  @override
  Widget build(context) {
    return Consumer(
      builder: (_, ref, child) {
        final locale = ref.watch(
          appSettingProvider.select((state) => state.locale),
        );
        final themeProps = ref.watch(themeSettingProvider);
        final textScale = themeProps.textScale;
        return PrismApp(
          debugShowCheckedModeBanner: false,
          navigatorKey: globalState.navigatorKey,
          onNavigationNotification: (_) => true,
          localizationsDelegates: const [
            appLocalizationsDelegate,
            AppUiLocalizations.delegate,
            GlobalWidgetsLocalizations.delegate,
          ],
          builder: (context, child) {
            final theme = material.Theme.of(context);
            final scheme = theme.colorScheme;
            // Use a foreground with guaranteed contrast against filled
            // buttons in both light and dark schemes. Some dark palettes
            // otherwise pair a deep button fill with a dark label.
            final filledForeground = scheme.primary.computeLuminance() > 0.45
                ? material.Colors.black
                : material.Colors.white;
            return material.Theme(
              data: theme.copyWith(
                filledButtonTheme: material.FilledButtonThemeData(
                  style: material.FilledButton.styleFrom(
                    backgroundColor: scheme.primary,
                    foregroundColor: filledForeground,
                    disabledBackgroundColor: scheme.surfaceContainerHighest,
                    disabledForegroundColor: scheme.onSurfaceVariant,
                  ),
                ),
                elevatedButtonTheme: material.ElevatedButtonThemeData(
                  style: material.ElevatedButton.styleFrom(
                    backgroundColor: scheme.primary,
                    foregroundColor: filledForeground,
                    disabledBackgroundColor: scheme.surfaceContainerHighest,
                    disabledForegroundColor: scheme.onSurfaceVariant,
                  ),
                ),
                outlinedButtonTheme: material.OutlinedButtonThemeData(
                  style: material.OutlinedButton.styleFrom(
                    foregroundColor: scheme.brightness == Brightness.dark
                        ? scheme.onSurface
                        : scheme.primary,
                  ),
                ),
                textButtonTheme: material.TextButtonThemeData(
                  style: material.TextButton.styleFrom(
                    foregroundColor: scheme.brightness == Brightness.dark
                        ? scheme.onSurface
                        : scheme.primary,
                  ),
                ),
              ),
              child: buildManagerStack(
                isDesktop: system.isDesktop,
                onConnectivityChanged: _handleConnectivityChanged,
                terminateSignals: _terminateSignals,
                child: Stack(
                  fit: StackFit.expand,
                  children: [
                    child!,
                    if (_showStartupCover)
                      const Positioned.fill(child: QndxxStartupSplash()),
                  ],
                ),
              ),
            );
          },
          title: appName,
          locale: getLocaleForString(locale),
          supportedLocales: AppLocalizations.supportedLocales,
          themeMode: themeProps.themeMode,
          theme: watchAppTheme(ref, Brightness.light),
          darkTheme: watchAppTheme(ref, Brightness.dark),
          textScale: textScale.enable ? textScale.scale : null,
          minTextScale: minTextScale,
          maxTextScale: maxTextScale,
          liquidGlass: switch (themeProps.liquidGlass) {
            // QNDXX's Android dock and the shop/support bars use glass as
            // part of the branded layout, even when the upstream default is
            // the non-glass mode on these platforms.
            LiquidGlassMode.none =>
              (system.isAndroid || system.isWindows)
                  ? LiquidGlassQuality.standard
                  : null,
            LiquidGlassMode.ultra => LiquidGlassQuality.ultra,
            LiquidGlassMode.standard => LiquidGlassQuality.standard,
          },
          emojiFont: (family: FontFamily.twEmoji.value, pattern: emojiPattern),
          stackedBanners: !ref.watch(isMobileViewProvider),
          bannerTopInset: ref.watch(overlayTopOffsetProvider),
          remoteFocus: system.isTV,
          floatingKeyboard: app?.floatingKeyboard,
          onGenerateRoute: (settings) => HomeRoute(
            settings: settings,
            builder: (_) => KeyboardInsetHold(child: child!),
          ),
        );
      },
      child: const HomePage(),
    );
  }

  @override
  void dispose() {
    linkManager.destroy();
    _autoUpdateProfilesTaskTimer?.cancel();
    super.dispose();
  }
}

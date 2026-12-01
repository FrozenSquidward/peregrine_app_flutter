/**
 * Peregrine App Flutter 入口。
 * 对应 HarmonyOS: EntryAbility.ets
 */

import 'dart:async';
import 'dart:io';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:provider/provider.dart';
import 'package:path/path.dart' as path;
import 'package:path_provider/path_provider.dart';

import 'common/log/logger.dart';
import 'common/theme/tokens.dart';
import 'providers/app_state.dart';
import 'services/approval_service.dart';
import 'services/approval_store.dart';
import 'services/device_store.dart';
import 'services/download_service.dart';
import 'services/file_store.dart';
import 'services/secure_store.dart';
import 'network/connection_service.dart';
import 'pages/add_device_page.dart';
import 'pages/agreement_page.dart';
import 'pages/device_manager_page.dart';
import 'pages/main_page.dart';
import 'pages/pairing_page.dart';
import 'pages/scan_page.dart';

// ---------------- 全局单例 ----------------
final AppState appState = AppState();
late final ConnectionService connectionService;

Future<void> main() async {
  WidgetsFlutterBinding.ensureInitialized();

  // 0. 外观设置（主题 / 字号 / 明文连接），必须在首帧前加载。
  await appState.loadAppearance();

  // 1. 文件系统路径
  final appDir = await getApplicationDocumentsDirectory();
  DownloadService.filesDir = path.join(appDir.path, 'peregrine_app');
  Directory(DownloadService.filesDir).createSync(recursive: true);

  // 2. 本地数据库初始化
  await ApprovalStore.init();
  await FileStore.init();

  // 3. 网络层单例
  connectionService = ConnectionService(appState);

  // 4. Service 层订阅通知
  ApprovalService.init(state: appState, conn: connectionService);

  // 5. 尝试连接上次配对的设备
  await _connectLastDevice();

  runApp(const PeregrineApp());
}

Future<void> _connectLastDevice() async {
  try {
    final devices = await DeviceStore.list();
    if (devices.isNotEmpty) {
      final currentId = await DeviceStore.loadCurrentId();
      final target = devices.where((d) => d.deviceId == currentId).firstOrNull ?? devices.first;
      if (!target.revoked) {
        final hasToken = await SecureStore.get(tokenAlias(target.deviceId));
        if (hasToken != null) {
          Log.info('Boot', '启动自动连接 ${target.deviceName}');
          await connectionService.connect(target);
        }
      }
    }
  } catch (e) {
    Log.warn('Boot', '启动自动连接失败: $e');
  }
}

// ---------------- MaterialApp ----------------

class PeregrineApp extends StatelessWidget {
  const PeregrineApp({super.key});

  @override
  Widget build(BuildContext context) {
    return ChangeNotifierProvider.value(
      value: appState,
      child: Consumer<AppState>(
        builder: (context, state, _) => MaterialApp(
          title: 'Peregrine',
          debugShowCheckedModeBanner: false,
          theme: _buildTheme(state.isLight),
          builder: (context, child) {
            final media = MediaQuery.of(context);
            return MediaQuery(
              data: media.copyWith(
                textScaler: TextScaler.linear(state.fontScale),
              ),
              child: child ?? const SizedBox.shrink(),
            );
          },
          home: const SplashPage(),
          onGenerateRoute: (settings) {
            final name = settings.name ?? '';
            switch (name) {
              case '/devices':
                return MaterialPageRoute(builder: (_) => const DeviceManagerPage());
              case '/add-device':
                return MaterialPageRoute(builder: (_) => const AddDevicePage());
              case '/scan':
                return MaterialPageRoute(builder: (_) => const ScanPage());
              case '/pairing':
                return MaterialPageRoute(builder: (_) => const PairingPage());
              case '/agreement':
                return MaterialPageRoute(builder: (_) => const AgreementPage());
            }
            return null;
          },
        ),
      ),
    );
  }

  ThemeData _buildTheme(bool light) {
    return ThemeData(
      brightness: light ? Brightness.light : Brightness.dark,
      useMaterial3: true,
      colorScheme: light
          ? ColorScheme.light(
              primary: Tokens.brandPrimary,
              onPrimary: Colors.white,
              surface: Tokens.bgElevated,
              onSurface: Tokens.textPrimary,
              surfaceContainer: Tokens.bgCard,
              surfaceContainerHighest: Tokens.bgInput,
              outline: Tokens.lineDivider,
            )
          : ColorScheme.dark(
              primary: Tokens.brandPrimary,
              onPrimary: Colors.white,
              surface: Tokens.bgElevated,
              onSurface: Tokens.textPrimary,
              surfaceContainer: Tokens.bgCard,
              surfaceContainerHighest: Tokens.bgInput,
              outline: Tokens.lineDivider,
            ),
      scaffoldBackgroundColor: Tokens.bgBase,
      appBarTheme: AppBarTheme(
        backgroundColor: Tokens.bgBase,
        foregroundColor: Tokens.textPrimary,
        elevation: 0,
      ),
      cardTheme: CardThemeData(
        color: Tokens.bgCard,
        elevation: 0,
        shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.circular(Tokens.radiusCard),
        ),
      ),
      dividerColor: Tokens.lineDivider,
      dividerTheme: DividerThemeData(
        color: Tokens.lineDivider,
        thickness: 1,
        space: 0,
      ),
      textTheme: TextTheme(
        displayLarge: TextStyle(fontSize: Tokens.fontSizeDisplay, color: Tokens.textPrimary),
        headlineMedium: TextStyle(fontSize: Tokens.fontSizeH1, color: Tokens.textPrimary),
        headlineSmall: TextStyle(fontSize: Tokens.fontSizeH2, color: Tokens.textPrimary),
        bodyLarge: TextStyle(fontSize: Tokens.fontSizeBody, color: Tokens.textPrimary),
        bodyMedium: TextStyle(fontSize: Tokens.fontSizeBodyS, color: Tokens.textSecondary),
        bodySmall: TextStyle(fontSize: Tokens.fontSizeCaption, color: Tokens.textTertiary),
      ),
    );
  }
}

/// 启动闪屏页：全屏展示 1024 大图，短暂停留后淡入主页面。
class SplashPage extends StatefulWidget {
  const SplashPage({super.key});

  @override
  State<SplashPage> createState() => _SplashPageState();
}

class _SplashPageState extends State<SplashPage> {
  Timer? _timer;

  @override
  void initState() {
    super.initState();
    SystemChrome.setSystemUIOverlayStyle(
      const SystemUiOverlayStyle(
        statusBarColor: Colors.transparent,
        statusBarIconBrightness: Brightness.dark,
        statusBarBrightness: Brightness.light,
        systemNavigationBarColor: Color(0xFFE3F4FE),
        systemNavigationBarDividerColor: Color(0xFFE3F4FE),
        systemNavigationBarIconBrightness: Brightness.dark,
      ),
    );
    _timer = Timer(const Duration(seconds: 2), _enterMain);
  }

  void _enterMain() {
    if (!mounted) return;
    Navigator.of(context).pushReplacement(
      PageRouteBuilder(
        transitionDuration: const Duration(milliseconds: 300),
        pageBuilder: (_, _, _) => const MainPage(),
        transitionsBuilder: (_, animation, _, child) =>
            FadeTransition(opacity: animation, child: child),
      ),
    );
  }

  @override
  void dispose() {
    _timer?.cancel();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: const Color(0xFFE3F4FE),
      body: SizedBox.expand(
        child: Image.asset(
          'assets/icons/splash_screen.png',
          fit: BoxFit.cover,
        ),
      ),
    );
  }
}

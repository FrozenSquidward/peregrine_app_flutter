/**
 * 应用全局状态管理：对应 HarmonyOS 的 AppStorage。
 * 用 ChangeNotifier + Provider 实现，让 UI 层可以观察连接状态、当前设备、审批等。
 */

import 'package:flutter/foundation.dart';
import 'package:shared_preferences/shared_preferences.dart';

import '../common/theme/tokens.dart';

class AppState extends ChangeNotifier {
  // ---------------- 设备 ----------------
  String _currentDeviceId = '';
  String _currentDeviceName = '';
  String _currentPcName = '';
  List<String> _capabilities = [];

  String get currentDeviceId => _currentDeviceId;
  String get currentDeviceName => _currentDeviceName;
  String get currentPcName => _currentPcName;
  List<String> get capabilities => List.unmodifiable(_capabilities);

  void updateDeviceIds(String deviceId) {
    if (_currentDeviceId != deviceId) {
      _currentDeviceId = deviceId;
      notifyListeners();
    }
  }

  void updateDeviceName(String name) {
    if (_currentDeviceName != name) {
      _currentDeviceName = name;
      notifyListeners();
    }
  }

  void updatePcName(String name) {
    if (_currentPcName != name) {
      _currentPcName = name;
      notifyListeners();
    }
  }

  void updateCapabilities(List<String> caps) {
    _capabilities = List.from(caps);
    notifyListeners();
  }

  // ---------------- 连接状态 ----------------
  String _connState = 'idle';
  String _connError = '';
  String _currentEndpoint = '';

  String get connState => _connState;
  String get connError => _connError;
  String get currentEndpoint => _currentEndpoint;

  void updateConnectionState(String state, String error, String endpoint) {
    _connState = state;
    _connError = error;
    _currentEndpoint = endpoint;
    notifyListeners();
  }

  // ---------------- 审批相关 ----------------
  int _approvalRevision = 0;
  int _approvalPendingCount = 0;
  String _approvalPromptId = '';
  bool _approvalOpen = false;

  int get approvalRevision => _approvalRevision;
  int get approvalPendingCount => _approvalPendingCount;
  String get approvalPromptId => _approvalPromptId;
  bool get approvalOpen => _approvalOpen;

  void bumpApprovalRevision() {
    _approvalRevision++;
    notifyListeners();
  }

  void updateApprovalPendingCount(int count) {
    _approvalPendingCount = count;
    notifyListeners();
  }

  void setApprovalPromptId(String id) {
    if (_approvalPromptId != id) {
      _approvalPromptId = id;
      notifyListeners();
    }
  }

  void setApprovalOpen(bool open) {
    if (_approvalOpen != open) {
      _approvalOpen = open;
      notifyListeners();
    }
  }

  // ---------------- 其他 ----------------
  int _devicesVersion = 0;
  bool _allowInsecureWs = false;
  bool _isLight = false;
  double _fontScale = 1;

  int get devicesVersion => _devicesVersion;
  bool get allowInsecureWs => _allowInsecureWs;
  bool get isLight => _isLight;
  double get fontScale => _fontScale;

  /// 启动时从本地读取外观设置（对应 HarmonyOS EntryAbility 的 preferences 初始化）。
  Future<void> loadAppearance() async {
    final prefs = await SharedPreferences.getInstance();
    final mode = prefs.getString('colorMode') ?? 'dark';
    _isLight = mode == 'light';
    Tokens.isLight = _isLight;
    _fontScale = prefs.getDouble('fontScale') ?? 1;
    _allowInsecureWs = prefs.getBool('allowInsecureWs') ?? false;
    notifyListeners();
  }

  Future<void> setColorMode(String mode) async {
    final light = mode == 'light';
    if (_isLight == light) return;
    _isLight = light;
    Tokens.isLight = light;
    notifyListeners();
    final prefs = await SharedPreferences.getInstance();
    await prefs.setString('colorMode', mode);
  }

  Future<void> setFontScale(double scale) async {
    if ((_fontScale - scale).abs() < 0.01) return;
    _fontScale = scale;
    notifyListeners();
    final prefs = await SharedPreferences.getInstance();
    await prefs.setDouble('fontScale', scale);
  }

  void bumpDevicesVersion() {
    _devicesVersion = DateTime.now().millisecondsSinceEpoch;
    notifyListeners();
  }

  void setAllowInsecureWs(bool value) {
    if (_allowInsecureWs != value) {
      _allowInsecureWs = value;
      notifyListeners();
      SharedPreferences.getInstance()
          .then((prefs) => prefs.setBool('allowInsecureWs', value));
    }
  }
}

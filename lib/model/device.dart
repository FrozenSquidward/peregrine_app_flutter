// 对应 HarmonyOS: entry/src/main/ets/model/device.ets
// 本地设备记录（Preferences 持久化，token 单独存 SecureStore）。

class DeviceRecord {
  String deviceId = '';
  String deviceName = '';
  String alias = '';
  String pcName = '';
  String endpoint = '';
  List<String> scopes = [];
  int pairedAt = 0;
  int lastSeenAt = 0;
  bool revoked = false;

  DeviceRecord();

  factory DeviceRecord.fromMap(Map<String, dynamic> map) {
    return DeviceRecord()
      ..deviceId = map['deviceId'] as String? ?? ''
      ..deviceName = map['deviceName'] as String? ?? ''
      ..alias = map['alias'] as String? ?? ''
      ..pcName = map['pcName'] as String? ?? ''
      ..endpoint = map['endpoint'] as String? ?? ''
      ..scopes = (map['scopes'] as List<dynamic>?)
              ?.map((e) => e as String)
              .toList() ??
          []
      ..pairedAt = (map['pairedAt'] as num?)?.toInt() ?? 0
      ..lastSeenAt = (map['lastSeenAt'] as num?)?.toInt() ?? 0
      ..revoked = map['revoked'] as bool? ?? false;
  }

  Map<String, dynamic> toMap() {
    return {
      'deviceId': deviceId,
      'deviceName': deviceName,
      'alias': alias,
      'pcName': pcName,
      'endpoint': endpoint,
      'scopes': scopes,
      'pairedAt': pairedAt,
      'lastSeenAt': lastSeenAt,
      'revoked': revoked,
    };
  }
}

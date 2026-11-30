/**
 * PIN / nonce 配对：临时匿名连接 → hello → pair.request → 落地并转正式连接。
 *
 * 对应 HarmonyOS: entry/src/main/ets/services/pairing-service.ets
 *
 * 流程：IdentityService.ensure() → WsChannel.open → hello → pair.request
 *      → SecureStore.put → DeviceStore.upsert → DeviceStore.setCurrent
 *      → (可选) ConnectionService.connect
 *
 * ConnectionService 单例由上层（AppState / Provider）创建并传入；
 * 若未传入则只完成本地存储，由调用方决定何时发起正式连接。
 */

import '../common/log/logger.dart';
import '../model/device.dart';
import '../network/connection_service.dart';
import '../network/protocol_constants.dart';
import '../network/protocol_models.dart';
import '../network/ws_channel.dart';
import 'device_store.dart';
import 'identity_service.dart';
import 'secure_store.dart';

/// PIN / nonce 配对流程。
class PairingService {
  PairingService._();

  /// 执行配对流程。
  ///
  /// [connection] 可选，若传入则在本地存储完成后立即调用
  /// [ConnectionService.connect] 发起正式业务连接。
  static Future<DeviceRecord> pair({
    required String endpoint,
    required String pin,
    required String nonce,
    required String alias,
    required String deviceName,
    ConnectionService? connection,
  }) async {
    final identity = await IdentityService.ensure();
    final channel = WsChannel();
    try {
      await channel.open(endpoint, helloTimeoutMs);

      // ---- hello ----
      final helloParams = HelloParams()
        ..protocolVersion = protocolVersion
        ..appVersion = appVersion;
      final helloRaw = await channel.request(
        Methods.hello,
        helloParams,
        helloTimeoutMs,
      );
      final hello = HelloResult.fromJson(helloRaw as Map<String, dynamic>);
      if (hello.protocolVersion != protocolVersion) {
        throw RpcError('PROTOCOL_MISMATCH', 'PC 端协议版本不兼容');
      }

      // ---- pair.request ----
      final pairParams = PairRequestParams()
        ..deviceId = identity.deviceId
        ..deviceName = deviceName
        ..publicKey = identity.publicKeyPem
        ..appVersion = appVersion;
      if (nonce.isNotEmpty) {
        pairParams.nonce = nonce;
      } else {
        pairParams.pin = pin;
      }

      final pairRaw = await channel.request(
        Methods.pairRequest,
        pairParams,
        pairTimeoutMs,
      );
      final response = PairResponse.fromJson(pairRaw as Map<String, dynamic>);
      if (!response.ok || response.deviceToken.isEmpty) {
        throw RpcError('PAIR_FAILED', '配对响应缺少 deviceToken');
      }

      // ---- 落地 ----
      await SecureStore.put(tokenAlias(identity.deviceId), response.deviceToken);

      final now = DateTime.now().millisecondsSinceEpoch;
      final record = DeviceRecord()
        ..deviceId = identity.deviceId
        ..deviceName = deviceName
        ..alias = alias
        ..pcName = hello.pcName
        ..endpoint = endpoint
        ..scopes = List.from(response.scopes)
        ..pairedAt = now
        ..lastSeenAt = now
        ..revoked = false;

      await DeviceStore.upsert(record);
      await DeviceStore.setCurrent(record.deviceId);
      Log.info('Pairing', '配对成功: ${record.pcName}');

      // ---- 转正式连接 ----
      if (connection != null) {
        await connection.connect(record);
      }
      return record;
    } finally {
      channel.close();
    }
  }
}

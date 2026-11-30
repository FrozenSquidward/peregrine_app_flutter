// 对应 HarmonyOS: entry/src/main/ets/model/transfer.ets
// 传输过程的共享状态：取消信号与进度快照。

class TransferSignal {
  bool canceled = false;

  void cancel() {
    canceled = true;
  }
}

class TransferProgress {
  int receivedBytes = 0;
  int totalBytes = 0;
  int receivedChunks = 0;
  int totalChunks = 0;

  int percent() {
    if (totalBytes <= 0) return 0;
    return ((receivedBytes * 100) / totalBytes).floor().clamp(0, 100);
  }
}

import 'dart:typed_data';

/// 非 Web 平台的空实现
class WebDownloader {
  static void download(String fileName, Uint8List bytes) {}
}

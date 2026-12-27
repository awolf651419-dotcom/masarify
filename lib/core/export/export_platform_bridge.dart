import 'package:flutter/services.dart';

/// Platform bridge abstraction for sharing CSV files and printing HTML to PDF.
abstract class ExportPlatformBridge {
  Future<bool> shareTextFile({
    required String fileName,
    required String mimeType,
    required String content,
  });

  Future<bool> printHtmlToPdf({
    required String jobName,
    required String htmlContent,
  });
}

/// Default bridge invoking `MethodChannel('com.masarify.app/export')`.
class MethodChannelExportBridge implements ExportPlatformBridge {
  MethodChannelExportBridge();

  static const MethodChannel _channel =
      MethodChannel('com.masarify.app/export');

  @override
  Future<bool> shareTextFile({
    required String fileName,
    required String mimeType,
    required String content,
  }) async {
    try {
      final result = await _channel.invokeMethod<bool>(
        'shareTextFile',
        <String, String>{
          'fileName': fileName,
          'mimeType': mimeType,
          'content': content,
        },
      );
      return result == true;
    } on MissingPluginException {
      return false;
    } on PlatformException {
      return false;
    }
  }

  @override
  Future<bool> printHtmlToPdf({
    required String jobName,
    required String htmlContent,
  }) async {
    try {
      final result = await _channel.invokeMethod<bool>(
        'printHtmlToPdf',
        <String, String>{
          'jobName': jobName,
          'htmlContent': htmlContent,
        },
      );
      return result == true;
    } on MissingPluginException {
      return false;
    } on PlatformException {
      return false;
    }
  }
}

/// Deterministic fake export bridge for tests.
class FakeExportPlatformBridge implements ExportPlatformBridge {
  String? lastSharedFileName;
  String? lastSharedMimeType;
  String? lastSharedContent;
  String? lastPdfJobName;
  String? lastPdfHtml;
  bool shouldSucceed = true;

  @override
  Future<bool> shareTextFile({
    required String fileName,
    required String mimeType,
    required String content,
  }) async {
    lastSharedFileName = fileName;
    lastSharedMimeType = mimeType;
    lastSharedContent = content;
    return shouldSucceed;
  }

  @override
  Future<bool> printHtmlToPdf({
    required String jobName,
    required String htmlContent,
  }) async {
    lastPdfJobName = jobName;
    lastPdfHtml = htmlContent;
    return shouldSucceed;
  }
}

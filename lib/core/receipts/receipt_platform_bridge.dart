import 'package:flutter/services.dart';

/// Platform bridge abstraction for camera/gallery receipt capture and OCR.
abstract class ReceiptPlatformBridge {
  Future<String?> captureReceiptImage();
  Future<String?> pickReceiptImage();
  Future<String> recognizeText(String imagePath);
}

/// Default bridge invoking `MethodChannel('com.masarify.app/receipts')`.
class MethodChannelReceiptBridge implements ReceiptPlatformBridge {
  MethodChannelReceiptBridge();

  static const MethodChannel _channel =
      MethodChannel('com.masarify.app/receipts');

  @override
  Future<String?> captureReceiptImage() async {
    try {
      return await _channel.invokeMethod<String>('captureReceiptImage');
    } on MissingPluginException {
      return null;
    } on PlatformException {
      return null;
    }
  }

  @override
  Future<String?> pickReceiptImage() async {
    try {
      return await _channel.invokeMethod<String>('pickReceiptImage');
    } on MissingPluginException {
      return null;
    } on PlatformException {
      return null;
    }
  }

  @override
  Future<String> recognizeText(String imagePath) async {
    try {
      final text = await _channel.invokeMethod<String>(
        'recognizeText',
        <String, String>{'imagePath': imagePath},
      );
      return text ?? '';
    } on MissingPluginException {
      return '';
    } on PlatformException {
      return '';
    }
  }
}

/// Deterministic fake bridge for unit and widget tests.
class FakeReceiptPlatformBridge implements ReceiptPlatformBridge {
  FakeReceiptPlatformBridge({
    this.nextImagePath,
    this.nextOcrText = '',
  });

  String? nextImagePath;
  String nextOcrText;
  int captureCalls = 0;
  int pickCalls = 0;
  int recognizeCalls = 0;

  @override
  Future<String?> captureReceiptImage() async {
    captureCalls++;
    return nextImagePath;
  }

  @override
  Future<String?> pickReceiptImage() async {
    pickCalls++;
    return nextImagePath;
  }

  @override
  Future<String> recognizeText(String imagePath) async {
    recognizeCalls++;
    return nextOcrText;
  }
}

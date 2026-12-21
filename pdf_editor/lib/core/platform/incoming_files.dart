import 'dart:async';

import 'package:flutter/services.dart';

/// PDF and Office (docx/xlsx/pptx) files opened from other apps ("Open with…" / share sheet).
class IncomingFiles {
  static const _channel = MethodChannel('arabic_pdf/intent');
  static final _controller = StreamController<String>.broadcast();

  static Stream<String> get stream => _controller.stream;

  static Future<String?> initialFile() async {
    try {
      return await _channel.invokeMethod<String>('getInitialFile');
    } on MissingPluginException {
      return null;
    }
  }

  static void listen() {
    _channel.setMethodCallHandler((call) async {
      if (call.method == 'onFile' && call.arguments is String) {
        _controller.add(call.arguments as String);
      }
    });
  }
}

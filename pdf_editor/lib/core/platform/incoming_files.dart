import 'dart:async';

import 'package:flutter/foundation.dart';
import 'package:flutter/services.dart';

/// Why a file sent by another app was not opened.
enum IncomingRejection {
  /// Not a content:// URI of another app (file://, or this app's own files).
  blocked,

  /// Over the size limit (1 GB).
  tooLarge,
}

/// What the platform side reports for one received file.
sealed class IncomingEvent {
  const IncomingEvent();

  /// `rejected:<reason>` from the platform side, else a path.
  @visibleForTesting
  static IncomingEvent? parse(Object? value) {
    if (value is! String || value.isEmpty) return null;
    if (value.startsWith('rejected:')) {
      final reason = value.substring('rejected:'.length);
      return IncomingRejected(reason == 'tooLarge' ? IncomingRejection.tooLarge : IncomingRejection.blocked);
    }
    return IncomingFile(value);
  }
}

class IncomingFile extends IncomingEvent {
  const IncomingFile(this.path);
  final String path;
}

class IncomingRejected extends IncomingEvent {
  const IncomingRejected(this.reason);
  final IncomingRejection reason;
}

/// PDF and Office (docx/xlsx/pptx) files opened from other apps ("Open with…" / share sheet).
class IncomingFiles {
  static const _channel = MethodChannel('arabic_pdf/intent');
  static final _controller = StreamController<IncomingEvent>.broadcast();

  static Stream<IncomingEvent> get stream => _controller.stream;

  static Future<IncomingEvent?> initialFile() async {
    try {
      return IncomingEvent.parse(await _channel.invokeMethod<String>('getInitialFile'));
    } on MissingPluginException {
      return null;
    }
  }

  static void listen() {
    _channel.setMethodCallHandler((call) async {
      if (call.method == 'onFile') {
        final e = IncomingEvent.parse(call.arguments);
        if (e != null) _controller.add(e);
      }
    });
  }
}

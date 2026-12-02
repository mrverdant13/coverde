// coverage:ignore-file
// Headless Chrome cannot run in the package unit tests.

import 'dart:async';
import 'dart:convert';
import 'dart:io';

/// Photographs [html] with headless Chrome.
///
/// The viewport is [width] by [height]. The PNG is then cropped to the
/// content: a terminal [terminalCard] is cropped to `.window` with a
/// transparent page behind it, and a report page is cropped to the last
/// visible element. The report body stretches to this tall viewport, so the
/// body box itself still includes the empty tail.
Future<void> chromeScreenshot({
  required File html,
  required File png,
  required int width,
  required int height,
  bool terminalCard = false,
}) async {
  final chrome = _chromeBinary();
  final portSocket = await ServerSocket.bind(InternetAddress.loopbackIPv4, 0);
  final port = portSocket.port;
  await portSocket.close();
  final profile = Directory.systemTemp.createTempSync('coverde_chrome_');
  final process = await Process.start(chrome, [
    '--headless=new',
    '--disable-gpu',
    '--no-sandbox',
    '--disable-dev-shm-usage',
    '--hide-scrollbars',
    '--force-device-scale-factor=1',
    '--remote-debugging-port=$port',
    '--remote-allow-origins=*',
    '--user-data-dir=${profile.path}',
    '--window-size=$width,$height',
    html.absolute.uri.toString(),
  ]);
  final stderrText = StringBuffer();
  process.stderr.transform(utf8.decoder).listen(stderrText.write);
  process.stdout.transform(utf8.decoder).listen((_) {});
  try {
    final socket = await WebSocket.connect(
      (await _pageSocket(port)).toString(),
    );
    final devtools = _DevTools(socket);
    try {
      await devtools.send('Page.enable');
      await devtools.send('Emulation.setDeviceMetricsOverride', {
        'width': width,
        'height': height,
        'deviceScaleFactor': 1,
        'mobile': false,
      });
      await devtools.send('Runtime.evaluate', {
        'expression': '''
(async () => {
  if (document.readyState !== 'complete') {
    await new Promise((resolve) => {
      addEventListener('load', resolve, {once: true});
    });
  }
  await document.fonts.ready;
})()
''',
        'awaitPromise': true,
      });
      final box = await _contentBox(devtools, terminalCard: terminalCard);
      if (terminalCard) {
        await devtools.send('Emulation.setDeviceMetricsOverride', {
          'width': box.width.ceil(),
          'height': box.height.ceil(),
          'deviceScaleFactor': 1,
          'mobile': false,
        });
        await devtools.send('Emulation.setDefaultBackgroundColorOverride', {
          'color': {'r': 0, 'g': 0, 'b': 0, 'a': 0},
        });
      }
      final shot = await devtools.send('Page.captureScreenshot', {
        'format': 'png',
        'omitBackground': terminalCard,
        if (!terminalCard)
          'clip': {
            'x': box.x,
            'y': box.y,
            'width': box.width,
            'height': box.height,
            'scale': 1,
          },
      });
      if (shot is! Map<String, dynamic> || shot['data'] is! String) {
        throw StateError('Chrome did not return a screenshot.\n$stderrText');
      }
      png.writeAsBytesSync(base64Decode(shot['data'] as String));
    } finally {
      await devtools.close();
    }
  } finally {
    process.kill();
    try {
      await process.exitCode.timeout(const Duration(seconds: 5));
    } on TimeoutException {
      process.kill(ProcessSignal.sigkill);
    }
    try {
      if (profile.existsSync()) profile.deleteSync(recursive: true);
    } on FileSystemException {
      // Chrome can release the profile directory after it exits.
    }
  }
}

Future<Uri> _pageSocket(int port) async {
  final client = HttpClient();
  try {
    for (var attempt = 0; attempt < 150; attempt++) {
      try {
        final request = await client.getUrl(
          Uri.parse('http://127.0.0.1:$port/json/list'),
        );
        final response = await request.close();
        if (response.statusCode != 200) {
          await response.drain<void>();
        } else {
          final body = await response.transform(utf8.decoder).join();
          final socket = _pageWebSocket(body);
          if (socket != null) return socket;
        }
      } on SocketException {
        // Chrome is still starting.
      }
      await Future<void>.delayed(const Duration(milliseconds: 100));
    }
  } finally {
    client.close(force: true);
  }
  throw StateError('Chrome DevTools did not expose a page.');
}

Uri? _pageWebSocket(String body) {
  final decoded = jsonDecode(body);
  if (decoded is! List<dynamic>) return null;
  for (final item in decoded) {
    if (item is! Map<String, dynamic>) continue;
    final url = item['webSocketDebuggerUrl'];
    if (item['type'] == 'page' && url is String) return Uri.parse(url);
  }
  return null;
}

Future<({double x, double y, double width, double height})> _contentBox(
  _DevTools devtools, {
  required bool terminalCard,
}) async {
  final evaluation = await devtools.send('Runtime.evaluate', {
    'expression': terminalCard ? _terminalBox : _reportBox,
    'returnByValue': true,
  });
  if (evaluation is! Map<String, dynamic>) {
    throw StateError('Chrome did not measure the screenshot.');
  }
  final remote = evaluation['result'];
  if (remote is! Map<String, dynamic>) {
    throw StateError('Chrome did not measure the screenshot.');
  }
  final value = remote['value'];
  if (value is! Map<String, dynamic>) {
    throw StateError('The screenshot content was not in the page.');
  }
  final box = (
    x: _number(value['x']),
    y: _number(value['y']),
    width: _number(value['width']),
    height: _number(value['height']),
  );
  if (box.width <= 0 || box.height <= 0) {
    throw StateError('The screenshot content has no visible area.');
  }
  return box;
}

const _terminalBox = '''
(() => {
  const node = document.querySelector('.window');
  if (!node) return null;
  const box = node.getBoundingClientRect();
  return {x: box.x, y: box.y, width: box.width, height: box.height};
})()
''';

const _reportBox = '''
(() => {
  const bodyStyle = getComputedStyle(document.body);
  const extra =
    (parseFloat(bodyStyle.paddingBottom) || 0) +
    (parseFloat(bodyStyle.marginBottom) || 0);
  let bottom = 0;
  for (const node of document.body.querySelectorAll('*')) {
    const box = node.getBoundingClientRect();
    if (box.width <= 0 || box.height <= 0) continue;
    bottom = Math.max(bottom, box.bottom);
  }
  return {
    x: 0,
    y: 0,
    width: window.innerWidth,
    height: Math.max(1, Math.ceil(bottom + extra)),
  };
})()
''';

double _number(Object? value) {
  if (value is num) return value.toDouble();
  throw StateError('Chrome returned a non-numeric measurement.');
}

final class _DevTools {
  _DevTools(this._socket) {
    _subscription = _socket.listen(
      (data) {
        final text = switch (data) {
          final String message => message,
          final List<int> bytes => utf8.decode(bytes),
          _ => null,
        };
        if (text == null) return;
        final decoded = jsonDecode(text);
        if (decoded is! Map<String, dynamic>) return;
        final id = decoded['id'];
        if (id is! int) return;
        final completer = _pending.remove(id);
        final error = decoded['error'];
        if (error != null) {
          completer?.completeError(StateError('$error'));
          return;
        }
        completer?.complete(decoded['result']);
      },
      onError: (Object error, StackTrace stackTrace) {
        for (final pending in _pending.values) {
          pending.completeError(error, stackTrace);
        }
        _pending.clear();
      },
    );
  }

  final WebSocket _socket;
  final _pending = <int, Completer<Object?>>{};
  var _nextId = 0;
  late final StreamSubscription<dynamic> _subscription;

  Future<Object?> send(String method, [Map<String, Object?>? params]) {
    final id = ++_nextId;
    final completer = Completer<Object?>();
    _pending[id] = completer;
    _socket.add(
      jsonEncode({
        'id': id,
        'method': method,
        if (params != null) 'params': params,
      }),
    );
    return completer.future.timeout(const Duration(seconds: 20));
  }

  Future<void> close() async {
    await _subscription.cancel();
    await _socket.close();
  }
}

String _chromeBinary() {
  const candidates = [
    '/Applications/Google Chrome.app/Contents/MacOS/Google Chrome',
    '/Applications/Chromium.app/Contents/MacOS/Chromium',
    'google-chrome',
    'google-chrome-stable',
    'chromium',
    'chromium-browser',
  ];
  for (final candidate in candidates) {
    if (candidate.contains('/') && File(candidate).existsSync()) {
      return candidate;
    }
    final found = Process.runSync('which', [candidate]);
    if (found.exitCode == 0) {
      final path = '${found.stdout}'.trim();
      if (path.isNotEmpty) return path;
    }
  }
  throw StateError(
    'Headless Chrome was not found. Install Google Chrome or Chromium.',
  );
}

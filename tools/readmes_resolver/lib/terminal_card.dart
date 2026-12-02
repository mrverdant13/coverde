/// Converts ANSI SGR text into HTML spans.
///
/// Handles the styles the coverage report emits: reset, bold, and the red,
/// green, and blue foregrounds.
String ansiToHtml(String input) {
  final buffer = StringBuffer();
  var open = false;
  var index = 0;

  void close() {
    if (!open) return;
    buffer.write('</span>');
    open = false;
  }

  while (index < input.length) {
    final escape = input.indexOf('\x1B[', index);
    if (escape == -1) {
      buffer.write(_escapeHtml(input.substring(index)));
      break;
    }
    buffer.write(_escapeHtml(input.substring(index, escape)));
    final end = input.indexOf('m', escape + 2);
    if (end == -1) {
      buffer.write(_escapeHtml(input.substring(escape)));
      break;
    }
    final codes = input
        .substring(escape + 2, end)
        .split(';')
        .map(int.tryParse)
        .whereType<int>()
        .toList();
    close();
    final reset = codes.isEmpty || codes.contains(0);
    if (!reset) {
      final styles = [
        for (final code in codes)
          if (_style(code) case final style?) style,
      ];
      if (styles.isNotEmpty) {
        buffer.write('<span style="${styles.join(';')}">');
        open = true;
      }
    }
    index = end + 1;
  }
  close();
  return buffer.toString();
}

/// A dark terminal window whose first line is [prompt].
///
/// The page behind the window is transparent. A screenshot cropped to the
/// window keeps the rounded corners clear of the page.
String terminalCardHtml({required String prompt, required String ansi}) {
  return '''
<!DOCTYPE html>
<html>
<head>
<meta charset="utf-8">
<style>
  html, body { margin: 0; background: transparent; }
  .window {
    margin: 0;
    padding: 22px 26px 28px;
    background: #1e1e1e;
    border-radius: 22px;
    color: #d4d4d4;
    font: 15px/1.45 ui-monospace, SFMono-Regular, Menlo, Consolas, monospace;
  }
  .dots { display: flex; gap: 8px; margin-bottom: 18px; }
  .dots i {
    width: 12px; height: 12px; border-radius: 50%; display: block;
  }
  .red { background: #ff5f57; }
  .yellow { background: #febc2e; }
  .green { background: #28c840; }
  .prompt { color: #c8c8c8; margin-bottom: 8px; }
  pre { margin: 0; white-space: pre; }
</style>
</head>
<body>
  <div class="window">
    <div class="dots"><i class="red"></i><i class="yellow"></i><i class="green"></i></div>
    <div class="prompt">→ ${_escapeHtml(prompt)}</div>
    <pre>${ansiToHtml(ansi)}</pre>
  </div>
</body>
</html>
''';
}

String? _style(int code) {
  return switch (code) {
    1 => 'font-weight:700',
    31 => 'color:#f14c4c',
    32 => 'color:#3dd68c',
    34 => 'color:#6cb6ff',
    91 => 'color:#ff7b72',
    92 => 'color:#7ee787',
    _ => null,
  };
}

String _escapeHtml(String text) {
  return text
      .replaceAll('&', '&amp;')
      .replaceAll('<', '&lt;')
      .replaceAll('>', '&gt;');
}

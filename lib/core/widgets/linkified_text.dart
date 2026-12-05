import 'package:flutter/gestures.dart';
import 'package:material_ui/material_ui.dart';
import 'package:units/core/theme/app_theme.dart';
import 'package:url_launcher/url_launcher.dart';

final _urlPattern = RegExp(
  r'''(https?://[^\s<>"']+|www\.[^\s<>"']+)''',
  caseSensitive: false,
);

/// Converts the simple HTML WebUntis uses in messages and texts to plain
/// text. Links keep their target: `<a href="x">label</a>` becomes `label (x)`.
String htmlToPlainText(String html) {
  var text = html.replaceAllMapped(
    RegExp(r'''<a\s[^>]*href\s*=\s*["']([^"']+)["'][^>]*>(.*?)</a>''',
        caseSensitive: false, dotAll: true),
    (m) {
      final href = m.group(1)!.trim();
      final label = m.group(2)!.replaceAll(RegExp(r'<[^>]+>'), '').trim();
      if (label.isEmpty || href.contains(label) || label.contains(href)) return href;
      return '$label ($href)';
    },
  );
  text = text
      .replaceAll(RegExp(r'<br\s*/?>', caseSensitive: false), '\n')
      .replaceAll(RegExp(r'</p>|</div>|</li>', caseSensitive: false), '\n')
      .replaceAll(RegExp(r'<li[^>]*>', caseSensitive: false), '• ')
      .replaceAll(RegExp(r'<[^>]+>'), '')
      .replaceAll('&nbsp;', ' ')
      .replaceAll('&amp;', '&')
      .replaceAll('&lt;', '<')
      .replaceAll('&gt;', '>')
      .replaceAll('&quot;', '"')
      .replaceAll('&#39;', "'")
      .replaceAll(RegExp(r'[ \t]+\n'), '\n')
      .replaceAll(RegExp(r'\n{3,}'), '\n\n');
  return text.trim();
}

/// Splits [text] into plain and link parts (used by [LinkifiedText], tested).
List<({String text, Uri? uri})> linkifySegments(String text) {
  final parts = <({String text, Uri? uri})>[];
  var last = 0;
  for (final match in _urlPattern.allMatches(text)) {
    var raw = match.group(0)!;
    // Trailing punctuation usually belongs to the sentence, not the URL.
    final trimmed = raw.replaceFirst(RegExp(r'[.,;:!?)\]]+$'), '');
    final end = match.start + trimmed.length;
    raw = trimmed;
    if (match.start > last) parts.add((text: text.substring(last, match.start), uri: null));
    final uri = Uri.tryParse(raw.toLowerCase().startsWith('www.') ? 'https://$raw' : raw);
    parts.add((text: raw, uri: uri));
    last = end;
  }
  if (last < text.length) parts.add((text: text.substring(last), uri: null));
  return parts;
}

/// Text with tappable web links (opened in the browser).
class LinkifiedText extends StatefulWidget {
  const LinkifiedText(this.text, {super.key, this.style});

  final String text;
  final TextStyle? style;

  @override
  State<LinkifiedText> createState() => _LinkifiedTextState();
}

class _LinkifiedTextState extends State<LinkifiedText> {
  final _recognizers = <TapGestureRecognizer>[];

  void _disposeRecognizers() {
    for (final r in _recognizers) {
      r.dispose();
    }
    _recognizers.clear();
  }

  @override
  void dispose() {
    _disposeRecognizers();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    _disposeRecognizers();
    final linkStyle = TextStyle(
      color: context.colors.accent,
      decoration: TextDecoration.underline,
      decorationColor: context.colors.accent.withValues(alpha: 0.5),
    );
    return Text.rich(
      TextSpan(
        style: widget.style,
        children: [
          for (final part in linkifySegments(widget.text))
            if (part.uri == null)
              TextSpan(text: part.text)
            else
              TextSpan(
                text: part.text,
                style: linkStyle,
                mouseCursor: SystemMouseCursors.click,
                recognizer: (TapGestureRecognizer()
                  ..onTap = () => launchUrl(part.uri!, mode: LaunchMode.externalApplication))
                  .also(_recognizers.add),
              ),
        ],
      ),
    );
  }
}

extension<T> on T {
  T also(void Function(T) action) {
    action(this);
    return this;
  }
}

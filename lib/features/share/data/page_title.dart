import 'dart:convert';

import 'package:http/http.dart' as http;

import '../../../core/log.dart';

/// Finds the title of a web page that was shared.
class PageTitle {
  const PageTitle({this.newClient = http.Client.new});

  final http.Client Function() newClient;

  /// The title is near the top, so the rest is not loaded.
  static const int _maxBytes = 256 * 1024;
  static const Duration _timeout = Duration(seconds: 8);

  static final RegExp _link = RegExp(r'https?://\S+', caseSensitive: false);

  /// The first web address in [text], or null.
  static Uri? linkIn(String text) {
    final link = _link.firstMatch(text)?[0];
    return link == null
        ? null
        : Uri.tryParse(link.replaceFirst(RegExp(r'[)\]}>.,!?"”]+$'), ''));
  }

  /// The title, or null if the page has none or does not answer.
  ///
  /// Every page is opened with encryption, also if the link says `http`.
  Future<String?> of(Uri link) async {
    final client = newClient();
    try {
      return await _load(client, link.replace(scheme: 'https'))
          .timeout(_timeout);
    } catch (e) {
      logFailure('No page title', e);
      return null;
    } finally {
      client.close();
    }
  }

  Future<String?> _load(http.Client client, Uri link, [int moves = 0]) async {
    // Follows a page that has moved by itself, because the new address could
    // be one without encryption.
    final response = await client.send(http.Request('GET', link)
      ..followRedirects = false
      ..headers['Accept'] = 'text/html'
      ..headers['User-Agent'] = 'Mozilla/5.0 (Android) AURA');
    final newAddress = response.headers['location'];
    if (response.statusCode ~/ 100 == 3 && newAddress != null) {
      if (moves == 5) return null;
      final next = link.resolve(newAddress).replace(scheme: 'https');
      return _load(client, next, moves + 1);
    }
    final type = response.headers['content-type'] ?? '';
    if (response.statusCode != 200 || !type.contains('html')) return null;
    final bytes = <int>[];
    await for (final chunk in response.stream) {
      bytes.addAll(chunk);
      if (bytes.length >= _maxBytes) break;
    }
    return titleIn(
        utf8.decode(bytes.take(_maxBytes).toList(), allowMalformed: true));
  }
}

/// The title that a page gives itself, for sharing if there is one.
///
/// Walks through the page once. A single pattern for a whole tag would take
/// minutes on a page that is made to be slow.
String? titleIn(String html) {
  String? title;
  final starts = RegExp('<(meta|title)', caseSensitive: false);
  var at = 0;
  while (true) {
    final start = starts.allMatches(html, at).firstOrNull;
    if (start == null) return title;
    final end = html.indexOf('>', start.end);
    if (end < 0) return title;
    at = end;
    if (end - start.start > 4000) continue;
    if (start[1]!.toLowerCase() == 'meta') {
      final shared = _sharingTitle(html.substring(start.start, end));
      if (shared != null) return shared;
    } else if (title == null) {
      final close = html.indexOf('<', end);
      if (close > 0) title = _clean(html.substring(end + 1, close));
    }
  }
}

String? _sharingTitle(String tag) {
  if (!RegExp(r'''property\s*=\s*["']og:title["']''', caseSensitive: false)
      .hasMatch(tag)) {
    return null;
  }
  final content =
      RegExp(r'''content\s*=\s*("([^"]*)"|'([^']*)')''', caseSensitive: false)
          .firstMatch(tag);
  return _clean(content?[2] ?? content?[3]);
}

String? _clean(String? text) {
  if (text == null) return null;
  if (text.length > 1000) text = text.substring(0, 1000);
  const names = {
    'amp': '&',
    'lt': '<',
    'gt': '>',
    'quot': '"',
    'apos': "'",
    'nbsp': ' '
  };
  final plain = text
      .replaceAllMapped(
          RegExp(r'&(#x[0-9a-f]+|#\d+|\w+);', caseSensitive: false), (m) {
        final name = m[1]!.toLowerCase();
        final code = name.startsWith('#x')
            ? int.tryParse(name.substring(2), radix: 16)
            : name.startsWith('#')
                ? int.tryParse(name.substring(1))
                : null;
        if (code != null && code > 0 && code <= 0x10FFFF) {
          return String.fromCharCode(code);
        }
        return names[name] ?? m[0]!;
      })
      .replaceAll(RegExp(r'\s+'), ' ')
      .trim();
  return plain.isEmpty ? null : plain;
}

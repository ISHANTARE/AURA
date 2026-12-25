import 'package:aura/features/share/data/page_title.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';

void main() {
  test('finds the link in a shared text', () {
    expect(PageTitle.linkIn('Look: https://a.org/x?y=1.')?.toString(),
        'https://a.org/x?y=1');
    expect(PageTitle.linkIn('no link here'), isNull);
    expect(PageTitle.linkIn('ftp://a.org'), isNull);
  });

  test('prefers the title for sharing, in any order of attributes', () {
    expect(
        titleIn('<title>Shop | Home</title>'
            '<meta content="Red shoes &amp; more" property="og:title">'),
        'Red shoes & more');
    expect(titleIn('<title>\n  Caf&#233;\n menu </title>'), 'Café menu');
    expect(titleIn('<p>nothing</p>'), isNull);
    expect(titleIn('<title> </title>'), isNull);
  });

  Future<String?> load(http.Response response) =>
      PageTitle(newClient: () => MockClient((_) async => response))
          .of(Uri.parse('https://a.org'));

  test('reads a page, and ignores errors and downloads', () async {
    const html = {'content-type': 'text/html; charset=utf-8'};
    expect(await load(http.Response('<title>Hi</title>', 200, headers: html)),
        'Hi');
    expect(await load(http.Response('<title>Hi</title>', 404, headers: html)),
        isNull);
    expect(
        await load(http.Response('<title>Hi</title>', 200,
            headers: {'content-type': 'application/zip'})),
        isNull);
  });

  test('no page is opened without encryption', () async {
    final asked = <String>[];
    Future<String?> of(String link, Map<String, String> redirects) => PageTitle(
        newClient: () => MockClient((request) async {
              asked.add('${request.url}');
              final to = redirects['${request.url}'];
              return to == null
                  ? http.Response('<title>Hi</title>', 200,
                      headers: {'content-type': 'text/html'})
                  : http.Response('', 301, headers: {'location': to});
            })).of(Uri.parse(link));

    expect(await of('http://a.org/x', {}), 'Hi');
    expect(asked, ['https://a.org/x']);

    asked.clear();
    expect(await of('https://a.org/x', {'https://a.org/x': '/y'}), 'Hi');
    expect(asked, ['https://a.org/x', 'https://a.org/y']);

    asked.clear();
    expect(await of('https://a.org', {'https://a.org': 'http://b.org'}), 'Hi');
    expect(asked, ['https://a.org', 'https://b.org']);

    asked.clear();
    expect(await of('https://a.org/', {'https://a.org/': '/'}), isNull);
    expect(asked.length, lessThan(10));
  });

  test('does not load a huge page to its end', () async {
    final page = '<title>Top</title>${'x' * 600000}<meta property="og:title" '
        'content="Bottom">';
    expect(
        await load(
            http.Response(page, 200, headers: {'content-type': 'text/html'})),
        'Top');
  });

  test('is quick with a page made to be slow', () {
    final watch = Stopwatch()..start();
    for (final trick in ['<title ', '<meta ', '<meta property ', '&amp']) {
      titleIn(trick * (256 * 1024 ~/ trick.length));
      titleIn('${trick * (256 * 1024 ~/ trick.length)}>');
    }
    expect(watch.elapsed, lessThan(const Duration(seconds: 2)));
  });
}

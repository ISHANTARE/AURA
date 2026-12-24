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

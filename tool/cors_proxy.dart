import 'dart:io';

Future<void> main() async {
  final rawTarget =
      Platform.environment['TARGET_HOST'] ?? 'https://htbla-grieskirchen.webuntis.com';
  final targetBase = (rawTarget.startsWith('http') ? rawTarget : 'https://$rawTarget')
      .replaceAll(RegExp(r'/+$'), '');
  final port = int.tryParse(Platform.environment['PORT'] ?? '') ?? 8085;
  final server = await HttpServer.bind(InternetAddress.loopbackIPv4, port);
  final client = HttpClient();
  stdout.writeln('CORS proxy listening on http://localhost:$port -> $targetBase');

  await for (final req in server) {
    final res = req.response;
    final origin = req.headers.value('origin');
    if (origin != null && origin.isNotEmpty) {
      res.headers.set('Access-Control-Allow-Origin', origin);
      res.headers.set('Vary', 'Origin');
    }
    res.headers.set('Access-Control-Allow-Credentials', 'true');
    res.headers.set('Access-Control-Allow-Methods', 'GET, POST, PUT, DELETE, OPTIONS');
    res.headers.set(
      'Access-Control-Allow-Headers',
      req.headers.value('access-control-request-headers') ?? 'Content-Type, Authorization, Cookie',
    );
    if (req.method == 'OPTIONS') {
      res.statusCode = HttpStatus.noContent;
      await res.close();
      continue;
    }
    if (!req.uri.path.startsWith('/WebUntis/')) {
      res.statusCode = HttpStatus.notFound;
      await res.close();
      continue;
    }
    final targetUri = Uri.parse(
      '$targetBase${req.uri.path}${req.uri.hasQuery ? '?${req.uri.query}' : ''}',
    );
    final upstreamReq = await client.openUrl(req.method, targetUri);
    req.headers.forEach((name, values) {
      final lower = name.toLowerCase();
      if (lower != 'host' && lower != 'origin' && lower != 'content-length') {
        for (final v in values) {
          upstreamReq.headers.add(name, v);
        }
      }
    });
    upstreamReq.add(await req.fold<List<int>>([], (buf, chunk) => buf..addAll(chunk)));
    final upstreamRes = await upstreamReq.close();
    res.statusCode = upstreamRes.statusCode;
    upstreamRes.headers.forEach((name, values) {
      final lower = name.toLowerCase();
      if (lower == 'set-cookie') {
        for (final v in values) {
          final stripped = v
              .replaceAll(RegExp(r';\s*Domain=[^;]*', caseSensitive: false), '')
              .replaceAll(RegExp(r';\s*Secure', caseSensitive: false), '');
          res.headers.add('set-cookie', stripped);
        }
      } else if (lower != 'transfer-encoding' && !lower.startsWith('access-control-')) {
        for (final v in values) {
          res.headers.add(name, v);
        }
      }
    });
    await res.addStream(upstreamRes);
    await res.close();
  }
}

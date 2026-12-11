import 'package:http/browser_client.dart';
import 'package:http/http.dart' as http;

/// Creates a [BrowserClient], optionally sending and receiving session cookies.
http.Client createHttpClient({bool withCredentials = true}) =>
    BrowserClient()..withCredentials = withCredentials;

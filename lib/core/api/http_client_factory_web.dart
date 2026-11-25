import 'package:http/browser_client.dart';
import 'package:http/http.dart' as http;

/// Creates a [BrowserClient] configured to send and receive session cookies.
http.Client createHttpClient() => BrowserClient()..withCredentials = true;

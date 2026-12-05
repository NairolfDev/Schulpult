import 'package:http/http.dart' as http;

/// Creates the default native [http.Client].
http.Client createHttpClient({bool withCredentials = true}) => http.Client();

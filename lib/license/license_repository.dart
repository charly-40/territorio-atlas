import 'dart:convert';
import 'dart:io';
import 'package:http/http.dart' as http;

class LicenseRepository {
  final String url;

  LicenseRepository(this.url);

  Future<Map<String, dynamic>?> fetchLicense(String token) async {
    final response = await http.get(Uri.parse(url));

    if (response.statusCode != 200) return null;

    final data = jsonDecode(response.body);
    final licenses = data['licenses'] as List;

    for (final l in licenses) {
      if (l['token'].toString().trim() == token.trim()) {
        return l;
      }
    }

    return null;
  }

  Future<DateTime?> fetchServerDate() async {
    final response = await http.head(Uri.parse(url));

    final dateHeader = response.headers['date'];
    if (dateHeader == null) return null;

    return HttpDate.parse(dateHeader);
  }
}

// Looks behind the security rules of the local emulators.
import 'dart:convert';
import 'dart:io';

import 'package:firebase_core/firebase_core.dart';

String get _project => Firebase.app().options.projectId;

Future<Map<String, dynamic>> _get(String url) async {
  final client = HttpClient();
  try {
    final request = await client.getUrl(Uri.parse(url));
    request.headers.set('Authorization', 'Bearer owner');
    final response = await request.close();
    final body = await response.transform(utf8.decoder).join();
    if (response.statusCode == 404) return {};
    if (response.statusCode != 200) {
      throw HttpException('${response.statusCode}: $body');
    }
    return body.startsWith('{') ? jsonDecode(body) : {};
  } finally {
    client.close();
  }
}

/// Opens the link of the newest confirmation message sent to [email].
Future<void> openVerificationLink(String email) async {
  final codes = await _get(
    'http://localhost:9099/emulator/v1/projects/$_project/oobCodes',
  );
  final link =
      (codes['oobCodes'] as List).lastWhere(
            (c) => c['email'] == email && c['requestType'] == 'VERIFY_EMAIL',
          )['oobLink']
          as String;
  await _get(link);
}

/// The names of all documents in [collection], whoever may read them.
Future<List<String>> documentsIn(String collection) async {
  final result = await _get(
    'http://localhost:8080/v1/projects/$_project/databases/(default)/documents/'
    '$collection?pageSize=300&showMissing=true',
  );
  return [
    for (final d in result['documents'] as List? ?? [])
      (d['name'] as String).split('/').last,
  ];
}

Future<List<String>> filesUnder(String prefix) async {
  final bucket = Firebase.app().options.storageBucket;
  final result = await _get(
    'http://localhost:9199/v0/b/$bucket/o'
    '?prefix=${Uri.encodeQueryComponent(prefix)}',
  );
  return [for (final f in result['items'] as List? ?? []) f['name'] as String];
}

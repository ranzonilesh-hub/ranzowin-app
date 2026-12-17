import 'dart:convert';

import 'package:firebase_auth/firebase_auth.dart';
import 'package:http/http.dart' as http;

class FirestoreRestService {
  static const _projectId = 'arena-tournament-b31e3';
  static const _database = '(default)';

  Uri _uri(String path) => Uri.parse(
    'https://firestore.googleapis.com/v1/projects/$_projectId/'
    'databases/$_database/documents/$path',
  );

  Future<List<Map<String, dynamic>>> listCollection(
    String collection, {
    Map<String, dynamic>? fieldEquals,
    String? orderBy,
    bool descending = false,
    int limit = 100,
  }) async {
    final user = FirebaseAuth.instance.currentUser;
    if (user == null) return [];
    final token = await user.getIdToken();
    final uri = Uri.parse(
      'https://firestore.googleapis.com/v1/projects/$_projectId/'
      'databases/$_database/documents:runQuery',
    );
    final from = <String, dynamic>{
      'collectionId': collection,
      'allDescendants': false,
    };
    final structuredQuery = <String, dynamic>{
      'from': [from],
      'limit': limit,
    };
    if (fieldEquals != null) {
      final filters = fieldEquals.entries
          .map(
            (entry) => {
              'fieldFilter': {
                'field': {'fieldPath': entry.key},
                'op': 'EQUAL',
                'value': _encodeValue(entry.value),
              },
            },
          )
          .toList();
      structuredQuery['where'] = filters.length == 1
          ? filters.first
          : {
              'compositeFilter': {'op': 'AND', 'filters': filters},
            };
    }
    if (orderBy != null) {
      structuredQuery['orderBy'] = [
        {
          'field': {'fieldPath': orderBy},
          'direction': descending ? 'DESCENDING' : 'ASCENDING',
        },
      ];
    }
    final body = <String, dynamic>{'structuredQuery': structuredQuery};
    final response = await http.post(
      uri,
      headers: {
        'Authorization': 'Bearer $token',
        'Content-Type': 'application/json',
      },
      body: jsonEncode(body),
    );
    if (response.statusCode < 200 || response.statusCode >= 300) {
      throw Exception('Firestore query failed (${response.statusCode})');
    }
    final decoded = jsonDecode(response.body) as List<dynamic>;
    return decoded
        .whereType<Map<String, dynamic>>()
        .where((row) => row['document'] is Map)
        .map((row) {
          final document = row['document'] as Map<String, dynamic>;
          final name = document['name']?.toString() ?? '';
          final id = name.split('/').last;
          return {
            'id': id,
            'fields': document['fields'] is Map
                ? Map<String, dynamic>.from(document['fields'] as Map)
                : <String, dynamic>{},
          };
        })
        .toList();
  }

  Future<List<Map<String, dynamic>>> listDocuments({
    required String collection,
    required String orderBy,
    bool descending = true,
    int limit = 100,
  }) {
    return listCollection(
      collection,
      orderBy: orderBy,
      descending: descending,
      limit: limit,
    );
  }

  Map<String, dynamic> decodeFields(Map<String, dynamic> fields) {
    return fields.map((key, value) => MapEntry(key, _decodeValue(value)));
  }

  dynamic _decodeValue(dynamic value) {
    if (value is! Map) return null;
    if (value.containsKey('stringValue')) return value['stringValue'];
    if (value.containsKey('integerValue')) {
      return int.tryParse(value['integerValue'].toString()) ?? 0;
    }
    if (value.containsKey('doubleValue')) return value['doubleValue'];
    if (value.containsKey('booleanValue')) return value['booleanValue'];
    if (value.containsKey('timestampValue')) {
      return DateTime.tryParse(value['timestampValue'].toString());
    }
    if (value.containsKey('nullValue')) return null;
    if (value.containsKey('arrayValue')) {
      final values = value['arrayValue']['values'] as List<dynamic>? ?? [];
      return values.map(_decodeValue).toList();
    }
    if (value.containsKey('mapValue')) {
      final fields = value['mapValue']['fields'] as Map<String, dynamic>? ?? {};
      return decodeFields(fields);
    }
    return null;
  }

  Future<Map<String, dynamic>?> getDocument(String path) async {
    final user = FirebaseAuth.instance.currentUser;
    if (user == null) return null;
    final token = await user.getIdToken();
    final response = await http.get(
      _uri(path),
      headers: {'Authorization': 'Bearer $token', 'Accept': 'application/json'},
    );
    if (response.statusCode == 404) return null;
    if (response.statusCode < 200 || response.statusCode >= 300) {
      throw Exception('Firestore read failed (${response.statusCode})');
    }
    return jsonDecode(response.body) as Map<String, dynamic>;
  }

  Future<Map<String, dynamic>?> getPublicDocument(String path) async {
    final user = FirebaseAuth.instance.currentUser;
    final headers = <String, String>{'Accept': 'application/json'};
    if (user != null) {
      headers['Authorization'] = 'Bearer ${await user.getIdToken()}';
    }
    final response = await http.get(_uri(path), headers: headers);
    if (response.statusCode == 404) return null;
    if (response.statusCode < 200 || response.statusCode >= 300) {
      throw Exception('Firestore read failed (${response.statusCode})');
    }
    return jsonDecode(response.body) as Map<String, dynamic>;
  }

  Map<String, dynamic> writeDocument(
    String path,
    Map<String, dynamic> fields, {
    List<String> serverTimestampFields = const [],
  }) {
    final encoded = <String, dynamic>{};
    for (final entry in fields.entries) {
      encoded[entry.key] = _encodeValue(entry.value);
    }

    final document = <String, dynamic>{
      'name': 'projects/$_projectId/databases/$_database/documents/$path',
      'fields': encoded,
    };

    return {
      'document': document,
      'serverTimestampFields': serverTimestampFields,
    };
  }

  Future<void> commitWrites(List<Map<String, dynamic>> writes) async {
    final user = FirebaseAuth.instance.currentUser;
    if (user == null) throw Exception('Not signed in');
    final token = await user.getIdToken();
    final uri = Uri.parse(
      'https://firestore.googleapis.com/v1/projects/$_projectId/'
      'databases/$_database/documents:commit',
    );

    final restWrites = <Map<String, dynamic>>[];

    for (var i = 0; i < writes.length; i++) {
      final write = writes[i];
      final restWrite = <String, dynamic>{'update': write['document']};
      final serverTimestampFields =
          write['serverTimestampFields'] as List<dynamic>? ?? const [];
      final maskedFields = <String>[
        ...write['document']['fields'].keys.cast<String>(),
        ...serverTimestampFields.cast<String>(),
      ];
      restWrite['updateMask'] = {'fieldPaths': maskedFields};
      final updateTransforms = <Map<String, dynamic>>[];
      for (final field in serverTimestampFields) {
        updateTransforms.add({
          'fieldPath': field,
          'setToServerValue': 'REQUEST_TIME',
        });
      }
      if (updateTransforms.isNotEmpty) {
        restWrite['updateTransforms'] = updateTransforms;
      }
      restWrites.add(restWrite);
    }

    final body = <String, dynamic>{'writes': restWrites};

    final response = await http.post(
      uri,
      headers: {
        'Authorization': 'Bearer $token',
        'Content-Type': 'application/json',
        'Accept': 'application/json',
      },
      body: jsonEncode(body),
    );
    if (response.statusCode < 200 || response.statusCode >= 300) {
      throw Exception('Firestore write failed (${response.statusCode})');
    }
  }

  dynamic _encodeValue(dynamic value) {
    if (value is bool) return {'booleanValue': value};
    if (value is int) return {'integerValue': value.toString()};
    if (value is double) return {'doubleValue': value};
    if (value is String) return {'stringValue': value};
    if (value is DateTime) {
      return {'timestampValue': value.toUtc().toIso8601String()};
    }
    if (value is List) {
      return {
        'arrayValue': {'values': value.map(_encodeValue).toList()},
      };
    }
    if (value is Map) {
      return {
        'mapValue': {
          'fields': value.map(
            (key, item) => MapEntry(key.toString(), _encodeValue(item)),
          ),
        },
      };
    }
    if (value == null) return {'nullValue': null};
    throw ArgumentError('Unsupported Firestore REST value: $value');
  }
}

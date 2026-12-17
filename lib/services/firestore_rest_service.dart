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
    final restWrites = <Map<String, dynamic>>[];

    for (final write in writes) {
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

    await _commitRestWrites(restWrites);
  }

  Future<void> approveDepositRequest(
    String requestId, {
    required int bonus,
  }) async {
    final request = await getDocument('deposit_requests/$requestId');
    if (request == null) throw Exception('Deposit request nahi mili');
    final requestFields = decodeFields(
      Map<String, dynamic>.from(request['fields'] as Map? ?? const {}),
    );
    if (requestFields['status'] != 'pending') {
      throw Exception('Ye request pehle hi process ho chuki hai');
    }

    final uid = (requestFields['uid'] ?? '').toString();
    final utr = (requestFields['utr'] ?? requestId).toString();
    final amount = (requestFields['amount'] as num?)?.toInt() ?? 0;
    final updateTime = request['updateTime']?.toString();
    if (uid.isEmpty || amount <= 0 || updateTime == null) {
      throw Exception('Deposit request data sahi nahi hai');
    }
    if (bonus < 0) throw ArgumentError.value(bonus, 'bonus');

    final coins = amount + bonus;
    await _commitRestWrites([
      _transformWrite('wallets/$uid', [
        {'fieldPath': 'balance', 'increment': _encodeValue(coins)},
        {'fieldPath': 'updatedAt', 'setToServerValue': 'REQUEST_TIME'},
      ]),
      _updateWrite(
        'deposit_requests/$requestId',
        {
          'status': 'approved',
          'coins': coins,
          'baseCoins': amount,
          'bonus': bonus,
        },
        serverTimestampFields: const ['processedAt'],
        updateTime: updateTime,
      ),
      _updateWrite(
        'wallet_transactions/deposit_$utr',
        {
          'uid': uid,
          'type': 'deposit',
          'amount': coins,
          'baseCoins': amount,
          'bonus': bonus,
          'utr': utr,
        },
        serverTimestampFields: const ['createdAt'],
        exists: false,
      ),
    ]);
  }

  Future<void> rejectDepositRequest(String requestId) async {
    final request = await getDocument('deposit_requests/$requestId');
    if (request == null) throw Exception('Deposit request nahi mili');
    final fields = decodeFields(
      Map<String, dynamic>.from(request['fields'] as Map? ?? const {}),
    );
    if (fields['status'] != 'pending') {
      throw Exception('Ye request pehle hi process ho chuki hai');
    }
    final updateTime = request['updateTime']?.toString();
    if (updateTime == null) {
      throw Exception('Deposit request ka update time nahi mila');
    }
    await _commitRestWrites([
      _updateWrite(
        'deposit_requests/$requestId',
        {'status': 'rejected'},
        serverTimestampFields: const ['processedAt'],
        updateTime: updateTime,
      ),
    ]);
  }

  Future<void> approveWithdrawalRequest(
    String requestId, {
    String? redeemCode,
  }) async {
    final request = await getDocument('withdraw_requests/$requestId');
    if (request == null) throw Exception('Withdrawal request nahi mili');
    final fields = decodeFields(
      Map<String, dynamic>.from(request['fields'] as Map? ?? const {}),
    );
    if (fields['status'] != 'pending') {
      throw Exception('Ye request pehle hi process ho chuki hai');
    }
    final updateTime = request['updateTime']?.toString();
    if (updateTime == null) {
      throw Exception('Withdrawal request ka update time nahi mila');
    }
    await _commitRestWrites([
      _updateWrite(
        'withdraw_requests/$requestId',
        {'status': 'approved', 'redeemCode': redeemCode ?? ''},
        serverTimestampFields: const ['approvedAt'],
        updateTime: updateTime,
      ),
    ]);
  }

  Future<void> grantManualCoins({
    required String uid,
    required int balance,
    required int winnings,
    required String grantId,
    required String reference,
  }) async {
    if (uid.isEmpty || balance < 0 || winnings < 0) {
      throw ArgumentError('Invalid manual coin grant');
    }
    await _commitRestWrites([
      _transformWrite('wallets/$uid', [
        {'fieldPath': 'balance', 'increment': _encodeValue(balance)},
        {'fieldPath': 'winnings', 'increment': _encodeValue(winnings)},
        {'fieldPath': 'updatedAt', 'setToServerValue': 'REQUEST_TIME'},
      ]),
      _updateWrite(
        'wallet_transactions/$grantId',
        {
          'uid': uid,
          'type': 'manual_grant',
          'amount': balance + winnings,
          'balanceAdded': balance,
          'winningsAdded': winnings,
          'reference': reference,
          'grantedBy': 'admin',
        },
        serverTimestampFields: const ['createdAt'],
        exists: false,
      ),
    ]);
  }

  Future<void> rejectWithdrawalRequest(String requestId) async {
    final request = await getDocument('withdraw_requests/$requestId');
    if (request == null) throw Exception('Withdrawal request nahi mili');
    final fields = decodeFields(
      Map<String, dynamic>.from(request['fields'] as Map? ?? const {}),
    );
    if (fields['status'] != 'pending') {
      throw Exception('Ye request pehle hi process ho chuki hai');
    }
    final uid = (fields['uid'] ?? '').toString();
    final amount = (fields['amount'] as num?)?.toInt() ?? 0;
    final winningsUsed = (fields['winningsUsed'] as num?)?.toInt() ?? amount;
    final updateTime = request['updateTime']?.toString();
    if (uid.isEmpty || amount <= 0 || updateTime == null) {
      throw Exception('Withdrawal request data sahi nahi hai');
    }

    await _commitRestWrites([
      _transformWrite('wallets/$uid', [
        {'fieldPath': 'balance', 'increment': _encodeValue(amount)},
        {'fieldPath': 'winnings', 'increment': _encodeValue(winningsUsed)},
        {'fieldPath': 'updatedAt', 'setToServerValue': 'REQUEST_TIME'},
      ]),
      _updateWrite(
        'withdraw_requests/$requestId',
        {'status': 'rejected'},
        serverTimestampFields: const ['rejectedAt'],
        updateTime: updateTime,
      ),
    ]);
  }

  Map<String, dynamic> _updateWrite(
    String path,
    Map<String, dynamic> fields, {
    List<String> serverTimestampFields = const [],
    String? updateTime,
    bool? exists,
  }) {
    final encoded = fields.map(
      (key, value) => MapEntry(key, _encodeValue(value)),
    );
    final write = <String, dynamic>{
      'update': {'name': _documentName(path), 'fields': encoded},
      'updateMask': {
        'fieldPaths': [...fields.keys, ...serverTimestampFields],
      },
    };
    if (serverTimestampFields.isNotEmpty) {
      write['updateTransforms'] = serverTimestampFields
          .map(
            (field) => {'fieldPath': field, 'setToServerValue': 'REQUEST_TIME'},
          )
          .toList();
    }
    if (updateTime != null) {
      write['currentDocument'] = {'updateTime': updateTime};
    } else if (exists != null) {
      write['currentDocument'] = {'exists': exists};
    }
    return write;
  }

  Map<String, dynamic> _transformWrite(
    String path,
    List<Map<String, dynamic>> fieldTransforms,
  ) => {
    'transform': {
      'document': _documentName(path),
      'fieldTransforms': fieldTransforms,
    },
  };

  String _documentName(String path) =>
      'projects/$_projectId/databases/$_database/documents/$path';

  Future<void> _commitRestWrites(List<Map<String, dynamic>> restWrites) async {
    final user = FirebaseAuth.instance.currentUser;
    if (user == null) throw Exception('Not signed in');
    final token = await user.getIdToken();
    final uri = Uri.parse(
      'https://firestore.googleapis.com/v1/projects/$_projectId/'
      'databases/$_database/documents:commit',
    );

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

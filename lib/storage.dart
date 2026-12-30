import 'dart:convert';
import 'dart:io';
import 'dart:typed_data';
import 'package:sqflite/sqflite.dart';
import 'package:uuid/uuid.dart';

typedef Visit = Map<String, Object?>;

class Store {
  final Database db;
  Store(this.db);
  static Future<Store> open() async => Store(
    await openDatabase(
      'fieldlog.db',
      version: 2,
      onUpgrade: (db, oldVersion, _) async {
        if (oldVersion < 2) {
          await db.execute('ALTER TABLE visits ADD COLUMN photo BLOB');
        }
      },
      onCreate: (db, _) => db.execute(
        '''CREATE TABLE visits(
 id TEXT PRIMARY KEY, shop TEXT NOT NULL, outcome TEXT NOT NULL, photo BLOB,
 note TEXT NOT NULL, visited_ms INTEGER NOT NULL, synced INTEGER NOT NULL DEFAULT 0)''',
      ),
    ),
  );

  Future<void> save(
    String shop,
    String outcome,
    String note,
    Uint8List? photo,
  ) async {
    await db.insert('visits', {
      'id': const Uuid().v4(),
      'shop': shop,
      'outcome': outcome,
      'note': note,
      'photo': photo,
      'visited_ms': DateTime.now().millisecondsSinceEpoch,
    });
  }

  Future<List<Visit>> today() {
    final now = DateTime.now();
    return db.query(
      'visits',
      where: 'visited_ms >= ? AND visited_ms < ?',
      whereArgs: [
        DateTime(now.year, now.month, now.day).millisecondsSinceEpoch,
        DateTime(now.year, now.month, now.day + 1).millisecondsSinceEpoch,
      ],
      orderBy: 'visited_ms DESC',
    );
  }

  Future<List<Visit>> pending() => db.query(
    'visits',
    columns: ['id'],
    where: 'synced=0',
    orderBy: 'visited_ms',
  );
  Future<void> mark(String id) async {
    await db.update('visits', {'synced': 1}, where: 'id=?', whereArgs: [id]);
  }
}

// A failed or interrupted upload leaves the durable row pending.
Future<void> flush(
  List<Visit> rows,
  Future<void> Function(Visit) upload,
  Future<void> Function(String) mark,
) async {
  for (final row in rows) {
    await upload(row);
    await mark(row['id'] as String);
  }
}

Future<String> discover() async {
  const host = String.fromEnvironment('API_HOST');
  if (host.isNotEmpty) return host;
  final socket = await RawDatagramSocket.bind(InternetAddress.anyIPv4, 0);
  try {
    socket.broadcastEnabled = true;
    socket.send(
      utf8.encode('fieldlog-find-v1'),
      InternetAddress('255.255.255.255'),
      8788,
    );
    final reply = await socket
        .where((event) => event == RawSocketEvent.read)
        .map((_) => socket.receive())
        .firstWhere(
          (packet) =>
              packet != null &&
              ascii.decode(packet.data, allowInvalid: true) ==
                  'fieldlog-api-v1',
        )
        .timeout(const Duration(seconds: 2));
    return reply!.address.address;
  } finally {
    socket.close();
  }
}

bool acknowledged(Visit row, Map<String, dynamic> reply) =>
    reply['id'] == row['id'] &&
    (row['photo'] == null || reply['photoSaved'] == true);

Future<void> sync(Store store) async {
  final rows = await store.pending();
  if (rows.isEmpty) return;
  final host = await discover();
  final client = HttpClient()..connectionTimeout = const Duration(seconds: 4);
  try {
    Future<void> post(Visit item) async {
      final row = (await store.db.query(
        'visits',
        where: 'id=?',
        whereArgs: [item['id']],
      )).single;
      final photo = row['photo'] as Uint8List?;
      final request = await client.post(host, 8787, '/visits');
      request.headers.contentType = ContentType.json;
      request.write(
        jsonEncode(
          {...row, 'photo': photo == null ? null : base64Encode(photo)}
            ..remove('synced'),
        ),
      );
      final response = await request.close();
      final body = await utf8.decoder.bind(response).join();
      if (response.statusCode != 200 || !acknowledged(row, jsonDecode(body))) {
        throw const HttpException('Missing acknowledgement');
      }
    }

    await flush(
      rows,
      (row) => post(row).timeout(const Duration(seconds: 30)),
      store.mark,
    );
  } finally {
    client.close(force: true);
  }
}

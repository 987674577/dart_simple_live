import 'dart:async';
import 'dart:convert';
import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:simple_live_app/requests/sync_client_request.dart';
import 'package:simple_live_app/services/sync_service.dart';

void main() {
  test('syncAccount posts bilibili and douyin cookies', () async {
    final server = await HttpServer.bind(InternetAddress.loopbackIPv4, 0);
    final received = Completer<Map<String, dynamic>>();
    final subscription = server.listen((request) async {
      final body = await utf8.decoder.bind(request).join();
      received.complete(jsonDecode(body) as Map<String, dynamic>);
      request.response
        ..statusCode = HttpStatus.ok
        ..headers.contentType = ContentType.json
        ..write('{"status":true,"message":"success"}');
      await request.response.close();
    });

    try {
      final client = SyncClinet(
        id: 'test',
        name: 'test',
        address: '127.0.0.1',
        port: server.port,
        type: 'app',
      );
      final result = await SyncClientRequest().syncAccount(
        client,
        bilibiliCookie: 'SESSDATA=bili',
        douyinCookie: 'sessionid=douyin',
      );
      final body = await received.future;

      expect(result, isTrue);
      expect(body['cookie'], 'SESSDATA=bili');
      expect(body['douyinCookie'], 'sessionid=douyin');
    } finally {
      await subscription.cancel();
      await server.close(force: true);
    }
  });

  test('syncAccount supports douyin-only login', () async {
    final server = await HttpServer.bind(InternetAddress.loopbackIPv4, 0);
    final received = Completer<Map<String, dynamic>>();
    final subscription = server.listen((request) async {
      final body = await utf8.decoder.bind(request).join();
      received.complete(jsonDecode(body) as Map<String, dynamic>);
      request.response
        ..statusCode = HttpStatus.ok
        ..headers.contentType = ContentType.json
        ..write('{"status":true,"message":"success"}');
      await request.response.close();
    });

    try {
      final client = SyncClinet(
        id: 'test',
        name: 'test',
        address: '127.0.0.1',
        port: server.port,
        type: 'app',
      );
      await SyncClientRequest().syncAccount(
        client,
        douyinCookie: 'sessionid=douyin',
      );
      final body = await received.future;

      expect(body.containsKey('cookie'), isFalse);
      expect(body['douyinCookie'], 'sessionid=douyin');
    } finally {
      await subscription.cancel();
      await server.close(force: true);
    }
  });
}

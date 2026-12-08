import 'dart:io';
import 'dart:convert';
import 'package:flutter_test/flutter_test.dart';
import 'package:webdav_client/webdav_client.dart';

void main() {
  test('webdav_client retries Basic authentication after a proxy challenge', () async {
    final server = await HttpServer.bind(InternetAddress.loopbackIPv4, 0);
    final authorizations = <String?>[];
    final methods = <String>[];
    final passwords = <String?>[];
    final subscription = server.listen((request) async {
      authorizations.add(request.headers.value('authorization'));
      methods.add(request.method);
      passwords.add(request.headers.value('x-proxy-token'));
      await request.drain<void>();
      if (authorizations.length == 1) {
        request.response.statusCode = 401;
        request.response.headers.set('www-authenticate', 'Basic realm="Jianguoyun WebDAV"');
      } else if (request.method == 'PROPFIND') {
        request.response.statusCode = 207;
        request.response.headers.contentType = ContentType('application', 'xml');
        request.response.write('<?xml version="1.0"?><d:multistatus xmlns:d="DAV:"/>');
      } else {
        request.response.statusCode = 200;
        if (request.method == 'GET') request.response.write('{"characters":[],"tasks":[]}');
      }
      await request.response.close();
    });
    final client = newClient('http://127.0.0.1:${server.port}/dav/', user:'test', password:'app-password')
      ..setHeaders({'X-Proxy-Token':'test-service-password'});
    try {
      expect(await client.readDir('/'), isEmpty);
      expect(authorizations, [null, 'Basic dGVzdDphcHAtcGFzc3dvcmQ=']);
      expect(passwords, ['test-service-password', 'test-service-password']);
      expect(utf8.decode(await client.read('/JX3Tasks/backup.json')), '{"characters":[],"tasks":[]}');
      expect(methods, ['PROPFIND','PROPFIND','OPTIONS','GET']);
      expect(authorizations.skip(1).every((value)=>value=='Basic dGVzdDphcHAtcGFzc3dvcmQ='), true);
    } finally {
      client.c.close(force:true);
      await subscription.cancel();
      await server.close(force:true);
    }
  });
}

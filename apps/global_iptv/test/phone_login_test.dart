import 'dart:convert';
import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:global_iptv/core/phone_login.dart';

void main() {
  setUpAll(() => HttpOverrides.global = null);

  test('IPv4 privado', () {
    expect(PhoneLoginServer.isPrivateIPv4('192.168.2.10'), isTrue);
    expect(PhoneLoginServer.isPrivateIPv4('10.0.0.5'), isTrue);
    expect(PhoneLoginServer.isPrivateIPv4('172.20.1.1'), isTrue);
    expect(PhoneLoginServer.isPrivateIPv4('8.8.8.8'), isFalse);
    expect(PhoneLoginServer.isPrivateIPv4('100.64.0.1'), isFalse);
  });

  test('telemóvel abre a página, envia a conta e o servidor fecha', () async {
    final login = PhoneLoginServer(defaultServer: 'http://srv:8080');
    final address = (await login.start(host: '127.0.0.1'))!;
    final client = HttpClient();
    // Sem o código certo não há página.
    final wrong = await client.getUrl(address.replace(path: '/outro'));
    expect((await wrong.close()).statusCode, 404);
    final page = await (await client.getUrl(address)).close();
    final html = await page.transform(utf8.decoder).join();
    expect(html, contains('value="http://srv:8080"'));
    // Falta a palavra-passe: pede outra vez.
    var post = await client.postUrl(address);
    post.headers.contentType = ContentType(
      'application',
      'x-www-form-urlencoded',
    );
    post.write('server=http%3A%2F%2Fsrv%3A8080&username=ana&password=');
    var reply = await (await post.close()).transform(utf8.decoder).join();
    expect(reply, contains('Preencha'));
    post = await client.postUrl(address);
    post.headers.contentType = ContentType(
      'application',
      'x-www-form-urlencoded',
    );
    post.write(
      'name=Sala&server=http%3A%2F%2Fsrv%3A8080&username=ana&password=p%26q',
    );
    reply = await (await post.close()).transform(utf8.decoder).join();
    expect(reply, contains('Pronto'));
    final data = (await login.result)!;
    expect(data.username, 'ana');
    expect(data.password, 'p&q');
    expect(data.name, 'Sala');
    client.close(force: true);
  });
}

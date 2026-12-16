import 'dart:async';
import 'dart:convert';
import 'dart:io';
import 'dart:typed_data';

import '../core/source_store.dart';

/// Estado da conta IPTV do cliente no ISPM.
enum AccountStatus { active, suspended, cancelled }

AccountStatus _parseStatus(Object? value) => switch (value?.toString()) {
  'active' => AccountStatus.active,
  'suspended' => AccountStatus.suspended,
  'cancelled' => AccountStatus.cancelled,
  _ => throw const ActivationException(
    ActivationError.server,
    'O portal devolveu um estado de conta desconhecido.',
  ),
};

/// Credenciais do middleware (API compatível com Xtream) entregues pelo ISPM.
class ServiceCredentials {
  const ServiceCredentials({
    required this.server,
    required this.username,
    required this.password,
  });
  final String server, username, password;

  static ServiceCredentials? tryParse(Object? value) {
    if (value is! Map) return null;
    final server = value['server'], user = value['username'];
    final pass = value['password'];
    if (server is! String || user is! String || pass is! String) return null;
    if (server.isEmpty || user.isEmpty || pass.isEmpty) return null;
    return ServiceCredentials(server: server, username: user, password: pass);
  }

  Map<String, String> toJson() => {
    'server': server,
    'username': username,
    'password': password,
  };

  SavedSource toSource(String name) => SavedSource(
    name: name,
    server: server,
    username: username,
    password: password,
  );
}

/// Sessão do dispositivo ativado. Guardada só no armazenamento seguro.
class OperatorSession {
  const OperatorSession({
    required this.token,
    required this.accountName,
    required this.status,
    required this.service,
    required this.lastCheckedAt,
    this.message = '',
    this.supportContact = '',
  });

  final String token;
  final String accountName;
  final AccountStatus status;
  final ServiceCredentials service;
  final DateTime lastCheckedAt;

  /// Texto do operador para o cliente (ex.: motivo da suspensão).
  final String message;
  final String supportContact;

  OperatorSession copyWith({
    AccountStatus? status,
    ServiceCredentials? service,
    DateTime? lastCheckedAt,
    String? message,
    String? supportContact,
    String? accountName,
  }) => OperatorSession(
    token: token,
    accountName: accountName ?? this.accountName,
    status: status ?? this.status,
    service: service ?? this.service,
    lastCheckedAt: lastCheckedAt ?? this.lastCheckedAt,
    message: message ?? this.message,
    supportContact: supportContact ?? this.supportContact,
  );

  Map<String, Object> toJson() => {
    'token': token,
    'account_name': accountName,
    'status': status.name,
    'service': service.toJson(),
    'last_checked_at': lastCheckedAt.toUtc().toIso8601String(),
    'message': message,
    'support_contact': supportContact,
  };

  static OperatorSession fromJson(Map<String, dynamic> json) {
    final service = ServiceCredentials.tryParse(json['service']);
    final token = json['token'];
    final checked = DateTime.tryParse(
      json['last_checked_at']?.toString() ?? '',
    );
    if (service == null ||
        token is! String ||
        token.isEmpty ||
        checked == null) {
      throw const FormatException('Sessão inválida');
    }
    return OperatorSession(
      token: token,
      accountName: json['account_name']?.toString() ?? '',
      status: _parseStatus(json['status']),
      service: service,
      lastCheckedAt: checked,
      message: json['message']?.toString() ?? '',
      supportContact: json['support_contact']?.toString() ?? '',
    );
  }
}

/// Resposta à verificação periódica da conta.
class AccountCheck {
  const AccountCheck({
    required this.status,
    this.accountName,
    this.service,
    this.message = '',
    this.supportContact,
  });
  final AccountStatus status;
  final String? accountName;
  final ServiceCredentials? service;
  final String message;
  final String? supportContact;
}

enum ActivationError {
  invalidCode,
  codeUsed,
  deviceLimit,
  unauthorized,
  network,
  server,
}

class ActivationException implements Exception {
  const ActivationException(this.kind, this.message);
  final ActivationError kind;
  final String message;
  @override
  String toString() => message;
}

/// Contrato com o portal do operador. Ver `docs/operator-activation.md`.
abstract class ActivationApi {
  Future<OperatorSession> activate({
    required String code,
    required String deviceId,
    required String deviceName,
  });

  /// Lança [ActivationException] com [ActivationError.unauthorized] quando o
  /// dispositivo foi removido da conta (o token deixou de ser válido).
  Future<AccountCheck> check(String token);

  Future<void> deactivate(String token);
}

class HttpActivationApi implements ActivationApi {
  HttpActivationApi({
    required String portalUrl,
    this.appVersion = '0.1.0',
    bool allowInsecure = false,
    HttpClient? client,
  }) : base = _parseBase(portalUrl, allowInsecure),
       _http = client ?? HttpClient();

  final Uri base;
  final String appVersion;
  final HttpClient _http;
  static const _timeout = Duration(seconds: 15);
  static const _maxBytes = 256 * 1024;

  static Uri _parseBase(String value, bool allowInsecure) {
    final uri = Uri.tryParse(value.trim());
    final schemes = allowInsecure ? const ['https', 'http'] : const ['https'];
    if (uri == null ||
        !schemes.contains(uri.scheme) ||
        uri.host.isEmpty ||
        uri.userInfo.isNotEmpty ||
        uri.hasQuery) {
      throw const ActivationException(
        ActivationError.server,
        'O endereço do portal do operador não está configurado corretamente.',
      );
    }
    return uri.replace(path: uri.path.replaceFirst(RegExp(r'/+$'), ''));
  }

  Uri _uri(String path) => base.replace(path: '${base.path}/api/iptv/v1/$path');

  Future<(int, Object?)> _send(
    String method,
    String path, {
    String? token,
    Map<String, Object?>? body,
  }) async {
    try {
      final request = await _http.openUrl(method, _uri(path)).timeout(_timeout);
      request.followRedirects = false;
      request.headers.set(HttpHeaders.acceptHeader, 'application/json');
      request.headers.set('X-App-Version', appVersion);
      if (token != null) {
        request.headers.set(HttpHeaders.authorizationHeader, 'Bearer $token');
      }
      if (body != null) {
        request.headers.contentType = ContentType.json;
        request.add(utf8.encode(jsonEncode(body)));
      }
      final response = await request.close().timeout(_timeout);
      final bytes = BytesBuilder(copy: false);
      var count = 0;
      await for (final chunk in response.timeout(_timeout)) {
        count += chunk.length;
        if (count > _maxBytes) {
          throw const ActivationException(
            ActivationError.server,
            'A resposta do portal é demasiado grande.',
          );
        }
        bytes.add(chunk);
      }
      final text = utf8.decode(bytes.takeBytes(), allowMalformed: true);
      Object? data;
      if (text.trim().isNotEmpty) {
        try {
          data = jsonDecode(text);
        } on FormatException {
          data = null;
        }
      }
      return (response.statusCode, data);
    } on ActivationException {
      rethrow;
    } catch (_) {
      throw const ActivationException(
        ActivationError.network,
        'Sem ligação ao serviço. Verifique a internet e tente novamente.',
      );
    }
  }

  static String _messageOf(Object? data, String fallback) {
    final message = data is Map ? data['message'] : null;
    return message is String && message.trim().isNotEmpty
        ? message.trim()
        : fallback;
  }

  ActivationException _error(int code, Object? data) {
    final reason = data is Map ? data['error']?.toString() : null;
    return switch ((code, reason)) {
      (_, 'code_used') => ActivationException(
        ActivationError.codeUsed,
        _messageOf(data, 'Este código já foi utilizado.'),
      ),
      (_, 'device_limit') => ActivationException(
        ActivationError.deviceLimit,
        _messageOf(
          data,
          'A conta atingiu o limite de dispositivos. Remova um no portal.',
        ),
      ),
      (401, _) => ActivationException(
        ActivationError.unauthorized,
        _messageOf(data, 'Este dispositivo já não está associado à conta.'),
      ),
      (404 || 422, _) => ActivationException(
        ActivationError.invalidCode,
        _messageOf(data, 'Código de ativação inválido ou expirado.'),
      ),
      _ => ActivationException(
        ActivationError.server,
        _messageOf(data, 'O serviço está indisponível. Tente mais tarde.'),
      ),
    };
  }

  @override
  Future<OperatorSession> activate({
    required String code,
    required String deviceId,
    required String deviceName,
  }) async {
    final (status, data) = await _send(
      'POST',
      'activate',
      body: {
        'code': code,
        'device_id': deviceId,
        'device_name': deviceName,
        'platform': Platform.operatingSystem,
        'app_version': appVersion,
      },
    );
    if (status != 200 && status != 201) throw _error(status, data);
    final token = data is Map ? data['token'] : null;
    final account = data is Map ? data['account'] : null;
    final service = ServiceCredentials.tryParse(
      data is Map ? data['service'] : null,
    );
    if (account is Map && service == null && account['status'] != 'active') {
      throw ActivationException(
        ActivationError.server,
        _messageOf(account, 'A conta IPTV não está ativa. Contacte o apoio.'),
      );
    }
    if (token is! String ||
        token.isEmpty ||
        account is! Map ||
        service == null) {
      throw const ActivationException(
        ActivationError.server,
        'O portal devolveu uma resposta incompleta.',
      );
    }
    return OperatorSession(
      token: token,
      accountName: account['name']?.toString() ?? '',
      status: _parseStatus(account['status']),
      service: service,
      lastCheckedAt: DateTime.now().toUtc(),
      message: account['message']?.toString() ?? '',
      supportContact: data is Map
          ? data['support_contact']?.toString() ?? ''
          : '',
    );
  }

  @override
  Future<AccountCheck> check(String token) async {
    final (status, data) = await _send('GET', 'session', token: token);
    if (status != 200) throw _error(status, data);
    final account = data is Map ? data['account'] : null;
    if (account is! Map) {
      throw const ActivationException(
        ActivationError.server,
        'O portal devolveu uma resposta incompleta.',
      );
    }
    return AccountCheck(
      status: _parseStatus(account['status']),
      accountName: account['name']?.toString(),
      service: ServiceCredentials.tryParse((data as Map)['service']),
      message: account['message']?.toString() ?? '',
      supportContact: data['support_contact']?.toString(),
    );
  }

  @override
  Future<void> deactivate(String token) async {
    final (status, data) = await _send('POST', 'deactivate', token: token);
    if (status != 200 && status != 204 && status != 401) {
      throw _error(status, data);
    }
  }

  void close() => _http.close(force: true);
}

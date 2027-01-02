import 'dart:async';
import 'dart:convert';
import 'dart:io';

import 'package:flutter/foundation.dart';
import 'package:flutter_secure_storage/flutter_secure_storage.dart';
import 'package:flutter_timezone/flutter_timezone.dart';
import 'package:geolocator/geolocator.dart';

import 'timezone_countries.dart';

/// De onde veio o país.
enum CountrySource {
  none(''),
  timezone('Fuso horário'),
  location('Localização'),
  manual('Escolhido por si');

  const CountrySource(this.label);
  final String label;
}

/// Resultado de pedir a localização.
enum LocationResult { ok, denied, off, failed }

/// Países de língua portuguesa (interface em português).
const lusophoneCountries = {'PT', 'BR', 'CV', 'AO', 'MZ', 'GW', 'ST', 'TL'};

const _french = {
  'FR', 'BE', 'LU', 'MC', 'CH', 'SN', 'CI', 'ML', 'BF', 'NE', 'TG', 'BJ', //
  'CM', 'GA', 'CG', 'CD', 'GN', 'MG', 'HT', 'MR', 'DJ', 'KM', 'TD', 'CF',
};
const _spanish = {
  'ES', 'MX', 'AR', 'CO', 'CL', 'PE', 'VE', 'EC', 'GT', 'CU', 'BO', 'DO', //
  'HN', 'PY', 'SV', 'NI', 'CR', 'PA', 'UY', 'GQ', 'PR',
};

/// Língua da interface (só há pt e en) que combina com o país.
String appLanguageForCountry(String code) =>
    lusophoneCountries.contains(code) ? 'pt' : 'en';

/// Língua dos títulos/descrições (Definições > Idioma) para o país.
String contentLanguageForCountry(String code) {
  if (code == 'BR') return 'pt-BR';
  if (lusophoneCountries.contains(code)) return 'pt-PT';
  if (_french.contains(code)) return 'fr-FR';
  if (_spanish.contains(code)) return 'es-ES';
  return 'en-US';
}

/// País pelo fuso horário IANA ("Atlantic/Cape_Verde" → "CV").
String? countryForTimezone(String id) => timezoneCountries[id.trim()];

/// Pergunta a posição aproximada e devolve o país. Separado para os testes.
abstract class CountryLocator {
  Future<(LocationResult, String?)> locate();
}

/// País do utilizador, para mostrar primeiro o que é do seu país (rádios,
/// podcasts, canais) e sugerir a língua. Guarda só o código do país:
/// a posição nunca fica guardada nem sai do aparelho tal como é.
class UserCountry extends ChangeNotifier {
  UserCountry({
    FlutterSecureStorage? storage,
    CountryLocator? locator,
    Future<String> Function()? timezone,
  }) : _storage = storage ?? const FlutterSecureStorage(),
       _locator = locator ?? GeoCountryLocator(),
       _timezone = timezone ?? _systemTimezone;

  static const _key = 'global_iptv_country_v1';
  final FlutterSecureStorage _storage;
  final CountryLocator _locator;
  final Future<String> Function() _timezone;
  Future<void>? _loading;

  /// Código ISO de 2 letras ("CV"), vazio se não se sabe.
  String code = '';
  CountrySource source = CountrySource.none;

  /// Já se perguntou ao utilizador se pode usar a localização.
  bool asked = false;

  bool get known => code.isNotEmpty;

  /// Já foi lido (só no arranque da app; os testes não o leem).
  bool get ready => _loading != null;

  /// País ou, sem ele, o que se dá por defeito.
  String or(String fallback) => known ? code : fallback;

  static Future<String> _systemTimezone() async =>
      (await FlutterTimezone.getLocalTimezone()).identifier;

  Future<void> load() => _loading ??= () async {
    try {
      final raw = await _storage.read(key: _key);
      if (raw != null) {
        final data = jsonDecode(raw);
        if (data is Map) {
          code = '${data['code'] ?? ''}';
          source =
              CountrySource.values
                  .where((s) => s.name == data['source'])
                  .firstOrNull ??
              CountrySource.none;
          asked = data['asked'] == true;
        }
      }
    } catch (_) {}
    // Sem escolha nem localização: o fuso horário do aparelho (não pede
    // nenhuma permissão).
    if (source == CountrySource.none || source == CountrySource.timezone) {
      await detectFromTimezone(save: false);
    }
    notifyListeners();
  }();

  Future<bool> detectFromTimezone({bool save = true}) async {
    try {
      final found = countryForTimezone(
        await _timezone().timeout(const Duration(seconds: 3)),
      );
      if (found == null) return false;
      code = found;
      source = CountrySource.timezone;
      if (save) await _save();
      notifyListeners();
      return true;
    } catch (_) {
      return false;
    }
  }

  /// Pede autorização à localização (aproximada) e guarda o país.
  Future<LocationResult> useLocation() async {
    asked = true;
    final (result, found) = await _locator.locate();
    if (result == LocationResult.ok && found != null) {
      code = found;
      source = CountrySource.location;
    }
    await _save();
    notifyListeners();
    return result;
  }

  /// "Agora não": não volta a perguntar; fica o país do fuso horário.
  Future<void> decline() async {
    asked = true;
    await _save();
    notifyListeners();
  }

  Future<void> choose(String value) async {
    code = value.toUpperCase();
    source = code.isEmpty ? CountrySource.none : CountrySource.manual;
    asked = true;
    await _save();
    notifyListeners();
  }

  Future<void> _save() async {
    try {
      await _storage.write(
        key: _key,
        value: jsonEncode({
          'code': code,
          'source': source.name,
          'asked': asked,
        }),
      );
    } catch (_) {}
  }
}

/// Localização aproximada (rede/Wi-Fi) e país por OpenStreetMap.
/// Só se envia a posição arredondada a ~10 km, e só o código do país fica.
class GeoCountryLocator implements CountryLocator {
  GeoCountryLocator({HttpClient Function()? client})
    : _client = client ?? HttpClient.new;
  final HttpClient Function() _client;

  @override
  Future<(LocationResult, String?)> locate() async {
    try {
      if (!await Geolocator.isLocationServiceEnabled()) {
        return (LocationResult.off, null);
      }
      var permission = await Geolocator.checkPermission();
      if (permission == LocationPermission.denied) {
        permission = await Geolocator.requestPermission();
      }
      if (permission == LocationPermission.denied ||
          permission == LocationPermission.deniedForever ||
          permission == LocationPermission.unableToDetermine) {
        return (LocationResult.denied, null);
      }
      final position = await Geolocator.getCurrentPosition(
        locationSettings: const LocationSettings(
          accuracy: LocationAccuracy.low,
          timeLimit: Duration(seconds: 20),
        ),
      );
      final found = await countryAt(position.latitude, position.longitude);
      return found == null
          ? (LocationResult.failed, null)
          : (LocationResult.ok, found);
    } catch (_) {
      return (LocationResult.failed, null);
    }
  }

  /// Código do país em [lat], [lon] (arredondados a 1 casa decimal).
  Future<String?> countryAt(double lat, double lon) async {
    final uri = Uri.https('nominatim.openstreetmap.org', '/reverse', {
      'format': 'jsonv2',
      'zoom': '3',
      'lat': lat.toStringAsFixed(1),
      'lon': lon.toStringAsFixed(1),
    });
    final client = _client()..connectionTimeout = const Duration(seconds: 8);
    try {
      final request = await client
          .getUrl(uri)
          .timeout(const Duration(seconds: 10));
      request.headers.set(HttpHeaders.userAgentHeader, 'GlobalIPTV-app');
      final response = await request.close().timeout(
        const Duration(seconds: 10),
      );
      if (response.statusCode != 200) return null;
      final body = await utf8.decodeStream(response);
      final data = jsonDecode(body);
      final cc = data is Map && data['address'] is Map
          ? '${(data['address'] as Map)['country_code'] ?? ''}'
          : '';
      return cc.length == 2 ? cc.toUpperCase() : null;
    } catch (_) {
      return null;
    } finally {
      client.close(force: true);
    }
  }
}

final userCountry = UserCountry();

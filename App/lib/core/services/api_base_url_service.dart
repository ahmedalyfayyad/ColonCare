import 'dart:convert';

import 'package:http/http.dart' as http;
import 'package:shared_preferences/shared_preferences.dart';

/// Raised when no URL is set or validation fails; callers map to user-facing errors.
class MissingApiBaseUrlException implements Exception {
  MissingApiBaseUrlException(this.message);
  final String message;

  @override
  String toString() => message;
}

/// Persists LAN/backend base URL and optional API secret (matches Flask `API_SECRET`).
class ApiBaseUrlService {
  ApiBaseUrlService(this._prefs);

  final SharedPreferences _prefs;

  static const String _keyBase = 'api_base_url';
  static const String _keySecret = 'api_secret';
  static const String _keyOpenAi = 'openai_api_key';

  String? get baseUrlOrNull {
    final s = _prefs.getString(_keyBase);
    return s == null || s.trim().isEmpty ? null : s.trim();
  }

  String? get apiSecretOrNull {
    final s = _prefs.getString(_keySecret);
    return (s == null || s.isEmpty) ? null : s;
  }

  Future<void> setBaseUrl(String raw) async {
    final err = validateBaseUrl(raw.trim());
    if (err != null) {
      throw ArgumentError(err);
    }
    await _prefs.setString(_keyBase, _normalize(raw.trim()));
  }

  Future<void> clearBaseUrl() async => _prefs.remove(_keyBase);

  Future<void> setApiSecret(String? secret) async {
    if (secret == null || secret.trim().isEmpty) {
      await _prefs.remove(_keySecret);
      return;
    }
    await _prefs.setString(_keySecret, secret.trim());
  }

  String? get openAiApiKeyOrNull {
    final s = _prefs.getString(_keyOpenAi);
    return (s == null || s.isEmpty) ? null : s;
  }

  Future<void> setOpenAiApiKey(String? key) async {
    if (key == null || key.trim().isEmpty) {
      await _prefs.remove(_keyOpenAi);
      return;
    }
    await _prefs.setString(_keyOpenAi, key.trim());
  }

  /// Same as [jsonHeaders] plus optional [X-OpenAI-Key] for chat and diagnosis-report.
  Map<String, String> jsonHeadersWithOpenAi() {
    final h = Map<String, String>.from(jsonHeaders());
    final k = openAiApiKeyOrNull;
    if (k != null) {
      h['X-OpenAI-Key'] = k;
    }
    return h;
  }

  /// Validates user input; returns `null` if OK, otherwise an error message.
  String? validateBaseUrl(String raw) {
    if (raw.isEmpty) return 'Enter a server URL (e.g. http://192.168.1.10:5005).';
    Uri uri;
    try {
      uri = Uri.parse(raw.contains('://') ? raw : 'http://$raw');
    } catch (_) {
      return 'Invalid URL.';
    }
    if (!uri.hasScheme || (uri.scheme != 'http' && uri.scheme != 'https')) {
      return 'Use http:// or https://';
    }
    if (!uri.hasAuthority || uri.host.isEmpty) {
      return 'Host is required (e.g. 192.168.1.10).';
    }
    final h = uri.host.toLowerCase();
    if (h == 'localhost' ||
        h == '127.0.0.1' ||
        h.startsWith('127.')) {
      return 'Use your computer\'s LAN IP, not localhost or 127.0.0.1.';
    }
    return null;
  }

  String _normalize(String raw) {
    var uri = Uri.parse(raw.contains('://') ? raw : 'http://$raw');
    if (!uri.hasPort && uri.scheme == 'http' && raw.endsWith(':80')) {
      uri = uri.replace(port: 80);
    }
    final noTrail =
        '${uri.scheme}://${uri.host}${uri.hasPort ? ':${uri.port}' : ''}';
    return noTrail.endsWith('/') ? noTrail.substring(0, noTrail.length - 1) : noTrail;
  }

  /// Throws [MissingApiBaseUrlException] if not configured or invalid.
  String requireBaseUrl() {
    final raw = baseUrlOrNull;
    if (raw == null) {
      throw MissingApiBaseUrlException(
        'Backend URL not set. Open Profile → Server connection and save your LAN server address.',
      );
    }
    final err = validateBaseUrl(raw);
    if (err != null) {
      throw MissingApiBaseUrlException(err);
    }
    return _normalize(raw);
  }

  Uri endpoint(String path) {
    final base = requireBaseUrl();
    final p = path.startsWith('/') ? path.substring(1) : path;
    return Uri.parse('$base/$p');
  }

  Map<String, String> jsonHeaders() {
    final h = <String, String>{'Content-Type': 'application/json; charset=utf-8'};
    final s = apiSecretOrNull;
    if (s != null) {
      h['X-API-Key'] = s;
    }
    return h;
  }

  /// GET `/health` — uses [apiSecretOverride] or stored secret.
  Future<({bool ok, String message})> probeHealth(
    http.Client client,
    String rawBase, {
    String? apiSecretOverride,
  }) async {
    final err = validateBaseUrl(rawBase.trim());
    if (err != null) {
      return (ok: false, message: err);
    }
    final base = _normalize(rawBase.trim());
    final uri = Uri.parse('$base/health');
    try {
      final secret = (apiSecretOverride != null && apiSecretOverride.trim().isNotEmpty)
          ? apiSecretOverride.trim()
          : apiSecretOrNull;
      final headers = <String, String>{};
      if (secret != null) {
        headers['X-API-Key'] = secret;
      }
      final res = await client.get(uri, headers: headers).timeout(
            const Duration(seconds: 12),
          );
      if (res.statusCode == 200) {
        try {
          final j = jsonDecode(res.body) as Map<String, dynamic>;
          final st = j['status']?.toString() ?? 'ok';
          return (ok: true, message: 'Connected ($st).');
        } catch (_) {
          return (ok: true, message: 'Connected (HTTP ${res.statusCode}).');
        }
      }
      return (
        ok: false,
        message: 'HTTP ${res.statusCode}: ${res.body.length > 200 ? res.body.substring(0, 200) : res.body}'
      );
    } catch (e) {
      return (ok: false, message: 'Request failed: $e');
    }
  }
}

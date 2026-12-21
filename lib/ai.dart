import 'dart:convert';
import 'package:http/http.dart' as http;
import 'package:shared_preferences/shared_preferences.dart';
import 'package:flutter/services.dart';

const kProxyUrl = String.fromEnvironment('PROXY_URL');
// Baked only into relay builds so live replies work right after install,
// before the owner ever opens Settings. It is a shared abuse gate, not the
// AI key: anyone who extracts it can spend relay quota, nothing more.
const kProxyCode = String.fromEnvironment('PROXY_CODE');
const kGeminiModel = 'gemini-3.5-flash-lite';

abstract interface class SecretStore {
  Future<String?> read(String key);
  Future<void> write(String key, String value);
  Future<void> delete(String key);
}

/// Android implementation backed by Android Keystore AES-GCM encryption.
/// The platform channel stores only authenticated ciphertext in preferences.
class AndroidKeystoreSecretStore implements SecretStore {
  static const _channel = MethodChannel('com.ctodrs.lumiai/secure_storage');

  @override
  Future<String?> read(String key) =>
      _channel.invokeMethod<String>('read', {'key': key});

  @override
  Future<void> write(String key, String value) =>
      _channel.invokeMethod<void>('write', {'key': key, 'value': value});

  @override
  Future<void> delete(String key) =>
      _channel.invokeMethod<void>('delete', {'key': key});
}

class Settings {
  String baseUrl;
  String apiKey;
  String model;
  String lang; // 'ar' | 'en'
  Settings({
    this.baseUrl = 'https://generativelanguage.googleapis.com/v1beta',
    this.apiKey = '',
    this.model = 'gemini-3.5-flash-lite',
    this.lang = 'ar',
  });

  /// Replaceable only to make credential persistence deterministic in tests.
  static SecretStore secretStore = AndroidKeystoreSecretStore();

  static Future<Settings> load() async {
    final p = await SharedPreferences.getInstance();
    final secretName = kProxyUrl.isEmpty ? 'apiKey' : 'accessCode';
    var secret = await secretStore.read(secretName);

    // One-time migration from the previous plaintext preference keys.
    if (secret == null || secret.isEmpty) {
      final legacyName = kProxyUrl.isEmpty ? 'apiKey' : 'accessCode';
      final legacy = p.getString(legacyName);
      if (legacy != null && legacy.isNotEmpty) {
        await secretStore.write(secretName, legacy);
        secret = legacy;
      }
    }
    // Clean up even if an earlier migration wrote encrypted data but was
    // interrupted before deleting the old plaintext preference.
    await p.remove('apiKey');
    await p.remove('accessCode');

    return Settings(
      apiKey: secret ?? (kProxyUrl.isNotEmpty ? kProxyCode : ''),
      model: p.getString('model') ?? 'gemini-3.5-flash-lite',
      lang: p.getString('lang') ?? 'ar',
    );
  }

  Future<void> save() async {
    final p = await SharedPreferences.getInstance();
    final secretName = proxied ? 'accessCode' : 'apiKey';
    final value = apiKey.trim();
    if (value.isEmpty) {
      await secretStore.delete(secretName);
    } else {
      await secretStore.write(secretName, value);
    }
    // Remove any legacy plaintext copies and cross-mode leftovers.
    await p.remove('apiKey');
    await p.remove('accessCode');
    await p.setString('model', model);
    await p.setString('lang', lang);
  }

  bool get proxied => kProxyUrl.isNotEmpty;
  bool get ready => apiKey.trim().isNotEmpty; // in proxy mode this is the user's access code, not an AI key
}

/// Loose shape sanity for a pasted direct-mode key: long enough and made of
/// the characters API keys use. A warning aid in Settings, never a hard gate.
bool plausibleKey(String k) {
  final v = k.trim();
  return v.length >= 20 && RegExp(r'^[A-Za-z0-9_\-]+$').hasMatch(v);
}

class Attachment {
  final String name;
  final String mime;
  final Uint8List bytes;
  Attachment(this.name, this.mime, this.bytes);
  bool get isImage => mime.startsWith('image/');
}

class Msg {
  final bool user;
  String text;
  final List<Attachment> files;
  Msg(this.user, this.text, [this.files = const []]);
}

String mimeFor(String name) {
  final n = name.toLowerCase();
  if (n.endsWith('.png')) return 'image/png';
  if (n.endsWith('.jpg') || n.endsWith('.jpeg')) return 'image/jpeg';
  if (n.endsWith('.webp')) return 'image/webp';
  if (n.endsWith('.pdf')) return 'application/pdf';
  return 'text/plain';
}

bool supportedAttachment(String name) => RegExp(
  r'\.(png|jpe?g|webp|pdf|txt|md|csv|json|log|yaml|yml)$',
  caseSensitive: false,
).hasMatch(name);

class AiException implements Exception {
  final String message;
  AiException(this.message);
  @override
  String toString() => message;
}

class AiClient {
  final Settings s;
  final Future<http.Response> Function(
    Uri, {
    Map<String, String>? headers,
    Object? body,
    Encoding? encoding,
  })
  post;
  AiClient(this.s, {this.post = http.post});

  static const _system =
      'You are Lumi AI, a warm, concise, general-purpose assistant. Reply in the '
      "user's language. Help with questions, writing and editing, and "
      'understanding images and files. When asked for code, return complete runnable '
      'code in Markdown fences, show the file structure, tests, setup and security '
      'considerations. When asked for forecasts, distinguish facts from assumptions, '
      'show scenarios and confidence, and clearly state that predictions are estimates '
      'rather than guarantees. If you are not sure, say so.';

  /// LUMI's identity and standing rules. The cognitive core builds every
  /// per-mode instruction on top of this text, never in place of it.
  static const baseSystem = _system;

  /// Long conversations are trimmed to the most recent turns so request
  /// size and token cost stay bounded; the live chat keeps the full history.
  static const maxTurns = 24;

  /// Native Gemini generateContent body. PDFs, images and text files all go
  /// inline; the OpenAI-compatible endpoint rejects PDF parts, so it is not used.
  /// [systemInstruction] replaces the default [baseSystem] text for this one
  /// request; null or blank keeps the default.
  static Map<String, dynamic> buildBody(
    List<Msg> history, {
    String? systemInstruction,
  }) {
    final turns = history.length > maxTurns
        ? history.sublist(history.length - maxTurns)
        : history;
    final contents = <Map<String, dynamic>>[];
    final latestUserIndex = turns.lastIndexWhere((m) => m.user);
    for (var turnIndex = 0; turnIndex < turns.length; turnIndex++) {
      final m = turns[turnIndex];
      if (!m.user) {
        contents.add({
          'role': 'model',
          'parts': [
            {'text': m.text},
          ],
        });
        continue;
      }
      var text = m.text;
      final parts = <Map<String, dynamic>>[];
      // Binary attachments are sent only with the latest user turn. Replaying
      // every historical PDF/image on each message bloats requests and
      // repeatedly transfers user files to the provider.
      if (turnIndex == latestUserIndex) {
        for (final f in m.files) {
          if (f.isImage || f.mime == 'application/pdf') {
            parts.add({
              'inline_data': {
                'mime_type': f.mime,
                'data': base64Encode(f.bytes),
              },
            });
          } else if (f.mime == 'text/plain') {
            final t = utf8.decode(f.bytes, allowMalformed: true);
            text +=
                '\n\n[File: ${f.name}]\n${t.length > 60000 ? t.substring(0, 60000) : t}';
          }
        }
      }
      parts.insert(0, {'text': text.isEmpty ? ' ' : text});
      contents.add({'role': 'user', 'parts': parts});
    }
    return {
      'system_instruction': {
        'parts': [
          {
            'text': systemInstruction == null || systemInstruction.trim().isEmpty
                ? _system
                : systemInstruction,
          },
        ],
      },
      'contents': contents,
    };
  }

  /// Minimal synthetic round trip so the owner can verify a freshly pasted
  /// key from Settings before chatting. Sends a fixed one-word prompt,
  /// never user content. Throws the same AiException values as reply.
  Future<void> ping() async {
    await reply([Msg(true, 'ping')]);
  }

  /// [geminiOptIn] is the per-request consent the relay enforces: only when
  /// it is true does the request carry the header that lets the relay route
  /// this one message to a content-retaining provider (Gemini). It is never
  /// persisted and defaults to the privacy-first path.
  ///
  /// [systemInstruction] is the cognitive core's per-mode instruction; when
  /// omitted the request carries the default [baseSystem] exactly as before.
  Future<String> reply(
    List<Msg> history, {
    bool geminiOptIn = false,
    String? systemInstruction,
  }) async {
    final body = buildBody(history, systemInstruction: systemInstruction);
    final base = (s.proxied ? kProxyUrl : s.baseUrl).trim().replaceAll(
      RegExp(r'/+$'),
      '',
    );
    final model = s.proxied ? kGeminiModel : s.model.trim();
    final uri = Uri.parse('$base/models/$model:generateContent');
    final loopback = uri.host == '127.0.0.1' || uri.host == 'localhost';
    if ((!loopback && uri.scheme != 'https') ||
        uri.host.isEmpty ||
        uri.userInfo.isNotEmpty) {
      throw AiException('network');
    }
    http.Response r;
    try {
      r = await post(
        uri,
        headers: {
          'Content-Type': 'application/json',
          // Direct mode: Gemini key. Proxy mode: the owner's access code.
          if (s.proxied)
            'Authorization': 'Bearer ${s.apiKey.trim()}',
          if (s.proxied && geminiOptIn) 'x-gemini-opt-in': 'true',
          if (!s.proxied) 'x-goog-api-key': s.apiKey.trim(),
        },
        body: jsonEncode(body),
      ).timeout(const Duration(seconds: 90));
    } catch (e) {
      throw AiException('network');
    }
    if (r.statusCode == 401 ||
        r.statusCode == 403 ||
        r.statusCode == 400 && r.body.contains('API key')) {
      throw AiException('auth');
    }
    if (r.statusCode == 503) {
      // The relay's "every free provider is out" signal carries what the
      // request needed, so the app can say exactly what is paused.
      try {
        final j = jsonDecode(utf8.decode(r.bodyBytes));
        if (j is Map && j['error'] == 'free_capacity') {
          final needs = j['needs'];
          throw AiException(
            needs == 'pdf' || needs == 'vision' ? 'free:$needs' : 'free:text',
          );
        }
      } catch (e) {
        if (e is AiException) rethrow;
      }
    }
    if (r.statusCode >= 400) throw AiException('http ${r.statusCode}');
    try {
      final j = jsonDecode(utf8.decode(r.bodyBytes)) as Map<String, dynamic>;
      final candidates = j['candidates'] as List?;
      if (candidates == null || candidates.isEmpty) {
        throw const FormatException();
      }
      final parts = candidates.first['content']?['parts'] as List? ?? const [];
      final text = parts.map((p) => (p['text'] ?? '').toString()).join().trim();
      if (text.isEmpty) throw const FormatException();
      return text;
    } catch (_) {
      throw AiException('response');
    }
  }
}

/// Provider disclosure consent. The chat shows the data-use disclosure and
/// needs an explicit yes before the first live request; the answer persists,
/// and bumping the key re-asks after a policy change.
/// Bumped to V2 when the default flipped to Cloudflare-first with per-request
/// Gemini opt-in; the new wording is shown once even after a V1 accept.
const kDisclosureKey = 'providerDisclosureV2';

Future<bool> disclosureAccepted() async {
  final p = await SharedPreferences.getInstance();
  return p.getBool(kDisclosureKey) ?? false;
}

Future<void> acceptDisclosure() async {
  final p = await SharedPreferences.getInstance();
  await p.setBool(kDisclosureKey, true);
}

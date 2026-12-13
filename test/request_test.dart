import 'dart:convert';
import 'dart:typed_data';

import 'package:flutter_test/flutter_test.dart';
import 'package:lumiai/ai.dart';

// Minimal fixtures: a tiny valid PDF header, 1x1 PNG bytes, and text content.
final pdf = Uint8List.fromList(
  utf8.encode('%PDF-1.4\n1 0 obj<<>>endobj\ntrailer<<>>\n%%EOF'),
);
final png = Uint8List.fromList(
  base64Decode(
    'iVBORw0KGgoAAAANSUhEUgAAAAEAAAABCAYAAAAfFcSJAAAADUlEQVR42mNkYPhfDwAChwGA60e6kgAAAABJRU5ErkJggg==',
  ),
);

List<Map<String, dynamic>> _parts(Map<String, dynamic> body) =>
    (body['contents'] as List).cast<Map<String, dynamic>>().single['parts']
        .cast<Map<String, dynamic>>();

void main() {
  test('PDF is sent as a Gemini inline-data file part', () {
    final body = AiClient.buildBody([
      Msg(true, 'summarize', [
        Attachment('a.pdf', 'application/pdf', pdf),
      ]),
    ]);
    final parts = _parts(body);
    final file = parts.firstWhere(
      (part) => part['inline_data']?['mime_type'] == 'application/pdf',
    );
    expect(base64Decode(file['inline_data']['data'] as String), pdf);
  });

  test('image is sent as a Gemini inline-data image part', () {
    final body = AiClient.buildBody([
      Msg(true, 'what is this', [
        Attachment('p.png', 'image/png', png),
      ]),
    ]);
    final parts = _parts(body);
    final image = parts.firstWhere(
      (part) => part['inline_data']?['mime_type'] == 'image/png',
    );
    expect(base64Decode(image['inline_data']['data'] as String), png);
  });

  test('text files are inlined and long text is cut', () {
    final big = Uint8List.fromList(utf8.encode('x' * 70000));
    final body = AiClient.buildBody([
      Msg(true, 'read', [Attachment('n.txt', 'text/plain', big)]),
    ]);
    final text = _parts(body).first['text'] as String;
    expect(text, contains('[File: n.txt]'));
    expect(text.length, lessThan(61000));
  });

  test('Gemini body uses system_instruction and preserves model turns', () {
    final body = AiClient.buildBody([Msg(true, 'hi'), Msg(false, 'hello')]);
    final contents = body['contents'] as List<Map<String, dynamic>>;
    expect(body['system_instruction']['parts'].single['text'], contains('Lumi AI'));
    expect(contents, [
      {
        'role': 'user',
        'parts': [
          {'text': 'hi'},
        ],
      },
      {
        'role': 'model',
        'parts': [
          {'text': 'hello'},
        ],
      },
    ]);
  });


  test('historical attachments are not retransmitted on later turns', () {
    final body = AiClient.buildBody([
      Msg(true, 'first prompt', [Attachment('old.pdf', 'application/pdf', pdf)]),
      Msg(false, 'summary of old file'),
      Msg(true, 'follow-up without an attachment'),
    ]);
    final contents = body['contents'] as List<Map<String, dynamic>>;
    final firstParts = (contents[0]['parts'] as List).cast<Map<String, dynamic>>();
    final lastParts = (contents[2]['parts'] as List).cast<Map<String, dynamic>>();
    expect(firstParts.any((part) => part.containsKey('inline_data')), false);
    expect(lastParts.any((part) => part.containsKey('inline_data')), false);
  });

  test('request body is bounded to the most recent turns', () {
    final history = [for (var i = 0; i < AiClient.maxTurns + 3; i++) Msg(true, 'm$i')];
    final contents = AiClient.buildBody(history)['contents'] as List;
    expect(contents, hasLength(AiClient.maxTurns));
    expect(contents.first['parts'].single['text'], 'm3');
    expect(contents.last['parts'].single['text'], 'm${AiClient.maxTurns + 2}');
  });
}

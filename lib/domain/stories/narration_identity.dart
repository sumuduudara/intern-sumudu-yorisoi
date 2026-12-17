import 'dart:convert';

import 'package:crypto/crypto.dart';

/// Exact spoken text identity shared with the offline TTS planner.
/// Preserve punctuation/spaces; normalize CRLF and trailing LF only.
String canonicalNarration(String text) => text
    .replaceAll('\r\n', '\n')
    .replaceAll('\r', '\n')
    .replaceFirst(RegExp(r'\n+$'), '');

String narrationSha256(String text) =>
    sha256.convert(utf8.encode(canonicalNarration(text))).toString();

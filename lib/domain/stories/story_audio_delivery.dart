/// Immutable Firestore media references. Reading these does not fetch or play audio.
class StoryAudioDelivery {
  const StoryAudioDelivery._(
    this.buildId,
    this.audioSha256,
    this.sizeBytes,
    this.credit,
    this._data,
  );

  final String buildId;
  final String audioSha256;
  final int sizeBytes;
  final String credit;
  final Map<String, Object?> _data;

  static const partNames = ['mp3_0', 'mp3_1', 'mp3_2', 'phonemes', 'envelope'];
  static final _sha256 = RegExp(r'^[0-9a-f]{64}$');

  factory StoryAudioDelivery.parse(
    Object? value, {
    required String storyId,
    required int revision,
    required String pet,
  }) {
    Never invalid() =>
        throw const FormatException('Invalid story media descriptor.');
    if (value is! Map ||
        value['schemaVersion'] != 'yorisoi-firestore-media-v1') {
      invalid();
    }
    final hash = value['audioSha256'];
    final configuration = value['configurationSha256'];
    final build = value['buildId'];
    final size = value['sizeBytes'];
    final credit = value['credit'];
    const credits = {
      'cat': 'VOICEVOX:ずんだもん',
      'rabbit': 'VOICEVOX:雨晴はう',
      'dog': 'VOICEVOX:雀松朱司',
      'dolphin': 'VOICEVOX:白上虎太郎',
    };
    final tag = revision.toString().padLeft(3, '0');
    if (hash is! String ||
        !_sha256.hasMatch(hash) ||
        configuration is! String ||
        !_sha256.hasMatch(configuration) ||
        build is! String ||
        build != '${storyId}_r${tag}_$configuration' ||
        size is! int ||
        size <= 0 ||
        credit is! String ||
        credit != credits[pet]) {
      invalid();
    }
    final parts = value['parts'];
    if (parts is! Map || parts.length != partNames.length) invalid();
    final checked = <String, Map<String, Object?>>{};
    for (final name in partNames) {
      final part = parts[name];
      if (part is! Map ||
          part['sha256'] is! String ||
          !_sha256.hasMatch(part['sha256'] as String) ||
          part['sizeBytes'] is! int ||
          (part['sizeBytes'] as int) <= 0 ||
          (part['sizeBytes'] as int) > 768 * 1024) {
        invalid();
      }
      checked[name] = Map.unmodifiable({
        'sizeBytes': part['sizeBytes'],
        'sha256': part['sha256'],
      });
    }
    final mp3Size = partNames
        .take(3)
        .fold(0, (sum, name) => sum + (checked[name]!['sizeBytes'] as int));
    if (size != mp3Size) invalid();
    return StoryAudioDelivery._(
      build,
      hash,
      size,
      credit,
      Map.unmodifiable({
        'schemaVersion': 'yorisoi-firestore-media-v1',
        'buildId': build,
        'audioSha256': hash,
        'configurationSha256': configuration,
        'sizeBytes': size,
        'credit': credit,
        'parts': Map<String, Map<String, Object?>>.unmodifiable(checked),
      }),
    );
  }

  String documentPathFor(String part) {
    if (!partNames.contains(part)) throw ArgumentError.value(part, 'part');
    return 'storyCandidates/$buildId/parts/$part';
  }

  ({String sha256, int sizeBytes}) part(String name) {
    if (!partNames.contains(name)) throw ArgumentError.value(name, 'name');
    final parts = _data['parts'] as Map<String, Map<String, Object?>>;
    final value = parts[name]!;
    return (
      sha256: value['sha256'] as String,
      sizeBytes: value['sizeBytes'] as int,
    );
  }

  Map<String, Object?> toJson() => _data;
}

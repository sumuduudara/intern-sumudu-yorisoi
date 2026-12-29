import 'dart:async';
import 'dart:convert';
import 'dart:typed_data';

import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:crypto/crypto.dart';

import '../../development/speech_envelope.dart';
import '../../domain/stories/story.dart';
import '../../domain/stories/story_audio_delivery.dart';
import '../../domain/stories/story_playback_request.dart';
import '../../repositories/firestore_story_repository.dart';
import '../../repositories/story_repository.dart';

enum StoryPlaybackError {
  withdrawn('このお話は現在公開されていません。'),
  missing('このお話の音声が見つかりませんでした。'),
  invalid('音声データの一致を確認できませんでした。'),
  permission('音声を取得する権限がありません。ログイン状態をご確認ください。'),
  network('音声を取得できませんでした。通信環境を確認して、再試行してください。');

  const StoryPlaybackError(this.message);
  final String message;
}

class StoryPlaybackException implements Exception {
  const StoryPlaybackException(this.error);
  final StoryPlaybackError error;
}

class StoryMediaPayload {
  const StoryMediaPayload({
    required this.bytes,
    required this.duration,
    required this.credit,
    required this.loadTiming,
  });

  final Uint8List bytes;
  final Duration duration;
  final String credit;
  final Future<StorySpeechTiming> Function() loadTiming;
}

class StorySpeechTiming {
  const StorySpeechTiming._(this.envelope, this.phonemes, this.decodedSamples);

  final SpeechEnvelope envelope;
  final List<({int endSample, String phoneme, String viseme})> phonemes;
  final int decodedSamples;
  static const sampleRate = 24000;

  static StorySpeechTiming parse({
    required Uint8List phonemes,
    required Uint8List envelope,
    required Story story,
    required String audioHash,
    required int samples,
  }) {
    Never invalid() =>
        throw const StoryPlaybackException(StoryPlaybackError.invalid);

    Map read(Uint8List bytes) {
      final data = jsonDecode(utf8.decode(bytes));
      if (data is! Map ||
          data['storyId'] != story.storyId ||
          data['revision'] != story.revision ||
          data['audioSha256'] != audioHash) {
        invalid();
      }
      return data;
    }

    try {
      final lip = read(phonemes);
      final fallback = read(envelope);
      if (lip['schemaVersion'] != 'yorisoi-phoneme-timeline-v1' ||
          lip['petType'] != story.petType.name ||
          lip['sampleRateHz'] != sampleRate ||
          lip['clock'] != 'gapless-decoded-pcm' ||
          lip['decodedSamples'] != samples ||
          lip['runs'] is! List ||
          fallback['durationMs'] != (samples * 1000 / sampleRate).round()) {
        invalid();
      }
      const visemes = {
        'closed',
        'rest',
        'open',
        'wide',
        'rounded_small',
        'wide_open',
        'rounded',
      };
      var end = 0;
      final cues = <({int endSample, String phoneme, String viseme})>[];
      for (final run in lip['runs'] as List) {
        if (run is! List || run.length != 3) invalid();
        final length = run[0];
        final phoneme = run[1];
        final shape = run[2];
        if (length is! int ||
            length <= 0 ||
            length % 256 != 0 ||
            phoneme is! String ||
            !RegExp(r'^[a-zA-Z]{1,4}$').hasMatch(phoneme) ||
            shape is! String ||
            !visemes.contains(shape)) {
          invalid();
        }
        end += length;
        if (end > samples) invalid();
        cues.add((endSample: end, phoneme: phoneme, viseme: shape));
      }
      if (end != samples || cues.isEmpty) invalid();
      return StorySpeechTiming._(
        SpeechEnvelope.parse(utf8.decode(envelope), audioHash),
        List.unmodifiable(cues),
        samples,
      );
    } on FormatException {
      invalid();
    }
  }
}

/// Gapless sample count in the Issue #45 CBR MPEG-2 mono profile.
int verifiedMp3Samples(Uint8List bytes) {
  Never invalid() =>
      throw const StoryPlaybackException(StoryPlaybackError.invalid);
  if (bytes.length < 576 ||
      bytes[0] != 255 ||
      bytes[1] != 243 ||
      bytes[2] != 164 ||
      bytes[3] >> 6 != 3 ||
      ascii.decode(bytes.sublist(13, 17), allowInvalid: true) != 'Info') {
    invalid();
  }
  final data = ByteData.sublistView(bytes);
  final frames = data.getUint32(21);
  if (data.getUint32(17) != 15 ||
      data.getUint32(25) != bytes.length ||
      (frames + 1) * 288 != bytes.length) {
    invalid();
  }
  for (var offset = 288; offset < bytes.length; offset += 288) {
    if (bytes[offset] != 255 ||
        (bytes[offset + 1] & 0xfe) != 242 ||
        (bytes[offset + 2] & 0xfe) != 164 ||
        bytes[offset + 3] >> 6 != 3) {
      invalid();
    }
  }
  final gapless = (bytes[154] << 16) | (bytes[155] << 8) | bytes[156];
  final delay = gapless >> 12;
  final padding = gapless & 4095;
  final samples = frames * 576 - delay - padding;
  if (delay <= 0 || padding <= 0 || samples <= 0 || samples >= 24000 * 600) {
    invalid();
  }
  return samples;
}

bool matchesMp3(Uint8List bytes, String hash, int size) =>
    bytes.length == size && sha256.convert(bytes).toString() == hash;

class StoryMediaPart {
  const StoryMediaPart({
    required this.storyId,
    required this.hash,
    required this.size,
    required this.bytes,
  });
  final String storyId;
  final String hash;
  final int size;
  final Uint8List bytes;
}

/// Validates a fresh catalog record and server-only Firestore reads. No player.
class PublishedStoryMediaLoader {
  PublishedStoryMediaLoader({required this.findStory, required this.getPart});

  factory PublishedStoryMediaLoader.firebase(FirebaseFirestore firestore) {
    final repo = FirestoreStoryRepository.firebase(firestore: firestore);
    return PublishedStoryMediaLoader(
      findStory: repo.findById,
      getPart: (path) async {
        final snap = await firestore
            .doc(path)
            .get(const GetOptions(source: Source.server));
        final row = snap.data();
        if (row == null) return null;
        final blob = row['blob'];
        if (row['storyId'] is! String ||
            row['sha256'] is! String ||
            row['sizeBytes'] is! int ||
            blob is! Blob) {
          throw const StoryPlaybackException(StoryPlaybackError.invalid);
        }
        return StoryMediaPart(
          storyId: row['storyId'] as String,
          hash: row['sha256'] as String,
          size: row['sizeBytes'] as int,
          bytes: blob.bytes,
        );
      },
    );
  }

  final Future<Story?> Function(String) findStory;
  final Future<StoryMediaPart?> Function(String) getPart;

  Future<T> _read<T>(Future<T> Function() operation) async {
    try {
      return await operation().timeout(const Duration(seconds: 15));
    } on TimeoutException {
      throw const StoryPlaybackException(StoryPlaybackError.network);
    } on FirebaseException catch (error) {
      throw StoryPlaybackException(switch (error.code) {
        'unauthenticated' ||
        'permission-denied' => StoryPlaybackError.permission,
        'not-found' => StoryPlaybackError.missing,
        _ => StoryPlaybackError.network,
      });
    } on StoryDataException catch (error) {
      throw StoryPlaybackException(switch (error.code) {
        StoryDataError.permissionDenied => StoryPlaybackError.permission,
        StoryDataError.invalidCatalog => StoryPlaybackError.withdrawn,
        _ => StoryPlaybackError.network,
      });
    }
  }

  Future<StoryMediaPayload> load(StoryPlaybackRequest request) async {
    final story = await _read(() => findStory(request.storyId));
    final selected = request.audioDelivery;
    final descriptor = story?.audioDelivery;
    if (story == null ||
        !story.isPublishable ||
        story.storyId != request.storyId ||
        story.revision != request.revision ||
        selected == null ||
        descriptor == null ||
        jsonEncode(selected.toJson()) != jsonEncode(descriptor.toJson())) {
      throw const StoryPlaybackException(StoryPlaybackError.withdrawn);
    }
    Future<Uint8List> part(String name) async {
      final expected = descriptor.part(name);
      final result = await _read(
        () => getPart(descriptor.documentPathFor(name)),
      );
      if (result == null) {
        throw const StoryPlaybackException(StoryPlaybackError.missing);
      }
      if (result.storyId != story.storyId ||
          result.hash != expected.sha256 ||
          result.size != expected.sizeBytes ||
          !matchesMp3(result.bytes, expected.sha256, expected.sizeBytes)) {
        throw const StoryPlaybackException(StoryPlaybackError.invalid);
      }
      return result.bytes;
    }

    // Future.wait preserves the requested part order, even when reads finish out of order.
    final chunks = await Future.wait([
      for (final key in StoryAudioDelivery.partNames.take(3)) part(key),
    ]);
    final joined = BytesBuilder(copy: false);
    for (final chunk in chunks) {
      joined.add(chunk);
    }
    final mp3 = joined.takeBytes();
    if (!matchesMp3(mp3, descriptor.audioSha256, descriptor.sizeBytes)) {
      throw const StoryPlaybackException(StoryPlaybackError.invalid);
    }
    final samples = verifiedMp3Samples(mp3);
    if (story.duration == null ||
        (story.duration! * StorySpeechTiming.sampleRate).round() != samples) {
      throw const StoryPlaybackException(StoryPlaybackError.invalid);
    }
    return StoryMediaPayload(
      bytes: mp3,
      duration: Duration(
        microseconds: (samples * 1000000 / StorySpeechTiming.sampleRate)
            .round(),
      ),
      credit: descriptor.credit,
      loadTiming: () async {
        final timing = await Future.wait([part('phonemes'), part('envelope')]);
        return StorySpeechTiming.parse(
          phonemes: timing[0],
          envelope: timing[1],
          story: story,
          audioHash: descriptor.audioSha256,
          samples: samples,
        );
      },
    );
  }
}

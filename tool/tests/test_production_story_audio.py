import array
import json
import math
import os
from pathlib import Path
import shutil
import sys
import tempfile
import unittest
import wave

sys.path.insert(0, str(Path(__file__).resolve().parents[1]))
import prepare_production_story_audio as audio


def query(speed=1.0):
    return dict(speedScale=speed, prePhonemeLength=.064, postPhonemeLength=.064,
                pauseLength=.064, pauseLengthScale=2, accent_phrases=[{
                    'moras': [
                        dict(consonant='m', consonant_length=.032, vowel='a', vowel_length=.064),
                        dict(consonant=None, vowel='U', vowel_length=.064),
                    ],
                    'pause_mora': dict(vowel_length=.010),
                }])


class ProductionAudioTests(unittest.TestCase):
    def test_phoneme_clock_applies_speed_rounding_and_pause_override(self):
        expected = [[3*256, 'pau'], [2*256, 'm'], [3*256, 'a'], [3*256, 'U'],
                    [9*256, 'pau']]
        self.assertEqual(audio.phoneme_runs([query(2)]), expected)
        self.assertEqual(audio.viseme('m'), 'closed')
        self.assertEqual(audio.viseme('a'), 'open')
        self.assertEqual(audio.viseme('o'), 'rounded')
        self.assertEqual(audio.viseme('U'), 'rest')

    def test_alignment_rejects_duration_change_and_shift(self):
        pcm = array.array('h', [round(3000*math.sin(i*.04+i*i*.0000007))
                               for i in range(audio.RATE)])
        with self.assertRaisesRegex(ValueError, 'decoded_length_mismatch'):
            audio.alignment(pcm, pcm[1:])
        shifted = array.array('h', [0] * 100) + pcm[:-100]
        with self.assertRaisesRegex(ValueError, 'decoded_waveform_out_of_sync'):
            audio.alignment(pcm, shifted)

    def test_fallback_uses_decoded_pcm_and_binds_identity(self):
        silence = [0]*960
        voiced = [2400]*960
        ident = dict(storyId='sad_cat_001', revision=3, audioSha256='a'*64)
        sidecar = audio.fallback(array.array('h', silence+voiced+silence), ident)
        self.assertEqual(sidecar['frameMs'], 40)
        self.assertEqual(sidecar['durationMs'], 120)
        self.assertEqual(sidecar['levels'], [0, 1, 0])
        self.assertTrue(all(sidecar[k] == v for k, v in ident.items()))

    def test_checksum_listing_rejects_an_extra_media_file(self):
        with tempfile.TemporaryDirectory() as directory:
            root = Path(directory)
            manifest = dict(stories=[dict(audioFile='a.mp3',
                lipSync={'path': 'a.lipsync.json'}, speechEnvelope={'path': 'a.envelope.json'})])
            names = {'manifest.json', 'a.mp3', 'a.lipsync.json', 'a.envelope.json'}
            for name in names:
                (root/name).write_bytes(b'fixture')
            self.assertEqual(len(audio.checksum_rows(root, manifest, names).splitlines()), 4)
            with self.assertRaisesRegex(ValueError, 'package_file_set_mismatch'):
                audio.checksum_rows(root, manifest, names | {'unregistered.mp3'})

    @unittest.skipUnless(os.environ.get('YORISOI_FFMPEG') or shutil.which('ffmpeg'),
                         'FFmpeg with libmp3lame is required for real MP3 roundtrip')
    def test_real_mp3_gapless_and_sidecar_binding(self):
        ffmpeg = os.environ.get('YORISOI_FFMPEG') or shutil.which('ffmpeg')
        q = query()
        # Long, changing tone with the same source length as the fixture query.
        q['accent_phrases'][0]['moras'][0]['vowel_length'] = 2.5
        queries = [q]
        count = sum(n for n, _ in audio.phoneme_runs(queries))
        with tempfile.TemporaryDirectory() as directory:
            parent = Path(directory)
            source, root = parent/'source', parent/'review'
            source.mkdir()
            path = source/'synthetic.wav'
            with wave.open(str(path), 'wb') as out:
                out.setparams((1, 2, audio.RATE, 0, 'NONE', 'not compressed'))
                frames = array.array('h', [round(3000*math.sin(i*.044+i*i*.0000008))
                                          for i in range(count)])
                if sys.byteorder != 'little':
                    frames.byteswap()
                out.writeframes(frames.tobytes())
            (source/'query.json').write_text(json.dumps(queries))
            entry = dict(audioFile=path.name, configurationSha256='b'*64,
                         audioSha256=audio.sha(path.read_bytes()),
                         querySha256=audio.sha(audio.canonical(queries)),
                         storyId='sad_cat_001', revision=3, emotion='sad', petType='cat',
                         title='Synthetic test only', contentSha256='c'*64,
                         credit='VOICEVOX:TEST', voice={}, settings={})
            generated = audio.build_story(ffmpeg, 'test', root, source, entry, True)
            self.assertEqual(generated['decodedSamples'], count)
            self.assertLessEqual(generated['timing']['maxAbsOffsetSamples'], 1)
            self.assertEqual(generated['audioStatus'], 'in_review')
            self.assertFalse(generated['audioApproved'])
            self.assertIsNone(generated['audioPath'])
            self.assertEqual(audio.build_story(ffmpeg, 'test', root, source, entry, False),
                             generated)
            lip = root/generated['lipSync']['path']
            wrong = json.loads(lip.read_text())
            wrong['revision'] = 4
            lip.write_text(json.dumps(wrong))
            with self.assertRaisesRegex(ValueError, 'sidecar_payload_mismatch'):
                audio.build_story(ffmpeg, 'test', root, source, entry, False)


if __name__ == '__main__':
    unittest.main()

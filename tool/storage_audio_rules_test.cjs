// Issue #14: actual local Rules evaluation; fixtures never touch cloud resources.
// Launch instructions and limitations: docs/audio_storage_spec.md, section 10.
const { readFileSync } = require('node:fs');
const { resolve } = require('node:path');
const { test } = require('node:test');
const assert = require('node:assert/strict');
const { initializeTestEnvironment, assertSucceeds, assertFails } = require('@firebase/rules-unit-testing');
const { doc, setDoc } = require('firebase/firestore');
const { ref, uploadBytes, deleteObject, getMetadata, getBytes, listAll } = require('firebase/storage');

function localEndpoint(name) {
  const value = process.env[name];
  if (!value || !/^127\.0\.0\.1:\d+$/.test(value)) {
    throw new Error(`${name} must be an explicit local 127.0.0.1 port.`);
  }
  const [host, port] = value.split(':');
  return { host, port: Number(port) };
}
const projectId = 'demo-yorisoi-storage-generation';
const bucket = `${projectId}.appspot.com`;
const build = 'a'.repeat(64), hash = 'b'.repeat(64), sourceHash = 'c'.repeat(64);
const objectPath = `audio/ja-JP/sad/cat/sad_cat_001/r002/${build}/sad_cat_001_r002.mp3`;
// Synthetic tiny bytes test authorization only, not decoding or real audio.
const bytes = Uint8Array.of(1, 2, 3, 4);
const metadata = {
  contentType: 'audio/mpeg',
  customMetadata: { audioSha256: hash, sourceContentSha256: sourceHash,
    configurationSha256: build, sourceRevisionTag: 'r002' },
};
const library = { publicationStatus: 'approved', language: 'ja-JP', schemaVersion: 'yorisoi-story-data-v1' };
function published(generation) {
  return {
    storyId: 'sad_cat_001', emotion: 'sad', petType: 'cat', language: 'ja-JP',
    isActive: true, humanApproved: true, approvalStatus: 'approved_text', audioStatus: 'ready',
    revision: 2, audioSourceRevision: 2, duration: 150, contentSha256: sourceHash,
    audioStorage: {
      schemaVersion: 'yorisoi-audio-object-v1', bucket, objectPath,
      sourceRevision: 2, revisionTag: 'r002', sourceContentSha256: sourceHash,
      configurationSha256: build, audioSha256: hash, generation,
      sizeBytes: bytes.length, durationSeconds: 150, audioStatus: 'ready', audioApproved: true,
    },
  };
}

test('Issue #14 Storage rules: generation-bound approval', async (t) => {
  const env = await initializeTestEnvironment({ projectId,
    firestore: { ...localEndpoint('FIRESTORE_EMULATOR_HOST'),
      rules: readFileSync(resolve(__dirname, '../firestore/story.rules'), 'utf8') },
    storage: { ...localEndpoint('FIREBASE_STORAGE_EMULATOR_HOST'),
      rules: readFileSync(resolve(__dirname, '../storage/audio.rules'), 'utf8') },
  });
  const writeStory = (story) => env.withSecurityRulesDisabled(async (context) => {
    await setDoc(doc(context.firestore(), 'stories/sad_cat_001'), story);
  });
  const signedRef = ref(env.authenticatedContext('local-reader').storage(`gs://${bucket}`), objectPath);
  const anonymousRef = ref(env.unauthenticatedContext().storage(`gs://${bucket}`), objectPath);
  let original;
  try {
    await env.clearFirestore();
    await env.clearStorage();
    await env.withSecurityRulesDisabled(async (context) => {
      await setDoc(doc(context.firestore(), 'storyLibraries/current'), library);
      original = (await uploadBytes(ref(context.storage(`gs://${bucket}`), objectPath), bytes, metadata)).metadata;
    });
    assert.match(original.generation, /^[1-9][0-9]*$/);
    const approved = published(original.generation);
    await writeStory(approved);

    await t.test('matching string generation permits metadata and content reads', async () => {
      const result = await assertSucceeds(getMetadata(signedRef));
      assert.equal(result.generation, original.generation);
      assert.deepEqual(new Uint8Array(await assertSucceeds(getBytes(signedRef))), bytes);
    });
    await t.test('mismatched generation denies metadata and content reads', async () => {
      await writeStory(published((BigInt(original.generation) + 1n).toString()));
      await assertFails(getMetadata(signedRef));
      await assertFails(getBytes(signedRef));
      await writeStory(approved);
    });
    await t.test('missing generation fails closed', async () => {
      const missing = published(original.generation);
      delete missing.audioStorage.generation;
      await writeStory(missing);
      await assertFails(getMetadata(signedRef));
      await writeStory(approved);
    });
    for (const value of [null, Number(original.generation), true, '', '0', '-1',
      `0${original.generation}`, `${original.generation}.0`, 'not-a-generation', [], {}]) {
      await t.test(`invalid generation denied: ${JSON.stringify(value)}`, async () => {
        await writeStory(published(value));
        await assertFails(getMetadata(signedRef));
        await writeStory(approved);
      });
    }
    await t.test('authentication, publication and client-write protections remain intact', async () => {
      await assertFails(getMetadata(anonymousRef));
      await assertFails(uploadBytes(signedRef, bytes, metadata));
      await assertFails(deleteObject(signedRef));
      await assertFails(listAll(ref(signedRef.storage, 'audio/ja-JP/sad/cat')));
      await writeStory({ ...approved, humanApproved: false });
      await assertFails(getMetadata(signedRef));
      await writeStory(approved);
      await env.withSecurityRulesDisabled(async (context) => {
        await setDoc(doc(context.firestore(), 'storyLibraries/current'), { ...library, publicationStatus: 'draft' });
      });
      await assertFails(getMetadata(signedRef));
      await env.withSecurityRulesDisabled(async (context) => {
        await setDoc(doc(context.firestore(), 'storyLibraries/current'), library);
      });
    });
    await t.test('recreated identical object cannot inherit approval; new generation must be reviewed', async () => {
      let recreated;
      await env.withSecurityRulesDisabled(async (context) => {
        const target = ref(context.storage(`gs://${bucket}`), objectPath);
        await deleteObject(target);
        recreated = (await uploadBytes(target, bytes, metadata)).metadata;
      });
      assert.notEqual(recreated.generation, original.generation);
      assert.equal(recreated.fullPath, original.fullPath);
      assert.equal(recreated.size, original.size);
      assert.deepEqual(recreated.customMetadata, original.customMetadata);
      await assertFails(getMetadata(signedRef));
      await assertFails(getBytes(signedRef));
      // Explicit metadata fixture update only; never approves real content.
      await writeStory(published(recreated.generation));
      await assertSucceeds(getMetadata(signedRef));
    });
  } finally {
    await env.clearStorage();
    await env.clearFirestore();
    await env.cleanup();
  }
});

// Issue #46 local/authorized Firestore workflow. No privileged Admin SDK bypass.
const { createHash } = require('node:crypto');
const { deepStrictEqual } = require('node:assert');
const { readFileSync, realpathSync } = require('node:fs');
const { resolve, sep } = require('node:path');
const { execFileSync } = require('node:child_process');
const {
  Bytes, Timestamp, doc, getDocFromServer, runTransaction, serverTimestamp,
} = require('firebase/firestore');

const keys = ['mp3_0', 'mp3_1', 'mp3_2', 'phonemes', 'envelope'];
const hash = data => createHash('sha256').update(data).digest('hex');
const requireValue = (condition, message) => { if (!condition) throw new Error(message); };
const buildPattern = /^[a-z]+_[a-z]+_[0-9]{3}_r[0-9]{3,}_[a-f0-9]{64}$/;
const sourceRef = (db, build) => {
  requireValue(buildPattern.test(build), 'Invalid build ID.');
  return doc(db, 'storyCandidates', build);
};
const partRef = (db, build, part) => doc(sourceRef(db, build), 'parts', part);
const reviewRef = (db, build) => doc(db, 'storyApprovals', build);
const libraryRef = db => doc(db, 'storyLibraries', 'current');

function checkAssets(story, parts) {
  const media = story.audioDelivery;
  requireValue(hash(story.storyText) === story.contentSha256, 'Manuscript hash mismatch.');
  for (const key of keys) {
    const ref = media.parts[key], bytes = parts[key];
    requireValue(bytes?.length === ref.sizeBytes && hash(bytes) === ref.sha256,
      'Media part checksum mismatch.');
  }
  const mp3 = Buffer.concat(keys.slice(0, 3).map(key => parts[key]));
  requireValue(mp3.length === media.sizeBytes && hash(mp3) === media.audioSha256
    && mp3.subarray(0, 3).equals(Buffer.from([255,243,164])), 'Audio checksum or format mismatch.');
  for (const [key, version] of [['phonemes','yorisoi-phoneme-timeline-v1'], ['envelope','yorisoi-speech-envelope-v1']]) {
    const sidecar = JSON.parse(parts[key].toString('utf8'));
    requireValue(sidecar.storyId === story.storyId && sidecar.revision === story.revision
      && sidecar.audioSha256 === media.audioSha256 && sidecar.schemaVersion === version,
    'Sidecar does not identify this story, revision and MP3.');
  }
  return mp3;
}

function localParts(root, entry) {
  const base = realpathSync(root);
  return Object.fromEntries(keys.map(key => {
    const input = entry.inputs[key];
    const path = realpathSync(resolve(base, input.path));
    requireValue(path.startsWith(base + sep), 'Package path escapes the review directory.');
    const data = readFileSync(path);
    const length = entry.story.audioDelivery.parts[key].sizeBytes;
    return [key, data.subarray(input.offset, input.offset + length)];
  }));
}

async function readParts(get, db, build) {
  return Object.fromEntries(await Promise.all(keys.map(async key => {
    const part = await get(partRef(db, build, key));
    requireValue(part.exists(), 'A registered media part is missing.');
    return [key, Buffer.from(part.data().blob.toUint8Array())];
  })));
}

async function register(db, entry, parts, uid) {
  const {buildId, story} = entry;
  requireValue(story.audioDelivery.buildId === buildId, 'Candidate build mismatch.');
  checkAssets(story, parts);
  const ref = sourceRef(db, buildId);
  const draft = {registrarUid:uid, story:{...story, createdAt:Timestamp.fromDate(new Date(story.createdAt))}};
  return runTransaction(db, async tx => {
    const existing = await tx.get(ref);
    if (existing.exists()) {
      deepStrictEqual(existing.data().story, draft.story, 'Conflicting candidate already exists.');
      checkAssets(existing.data().story, await readParts(p => tx.get(p), db, buildId));
      return 'unchanged';
    }
    tx.set(ref, draft);
    for (const key of keys) {
      tx.set(partRef(db, buildId, key), {
        ...story.audioDelivery.parts[key], storyId:story.storyId,
        blob:Bytes.fromUint8Array(parts[key]),
      });
    }
    return 'registered';
  });
}

async function approve(db, build, uid) {
  return runTransaction(db, async tx => {
    const draft = (await tx.get(sourceRef(db, build))).data();
    requireValue(draft, 'Register the candidate first.');
    const ref = reviewRef(db, build);
    const review = (await tx.get(ref)).data();
    const story = draft.story;
    checkAssets(story, await readParts(p => tx.get(p), db, build));
    requireValue(draft.registrarUid !== uid, 'A different reviewer is required.');
    if (review) {
      requireValue(review.decision === 'approved' && review.audioSha256 === story.audioDelivery.audioSha256
        && review.contentSha256 === story.contentSha256, 'Conflicting approval already exists.');
      return 'unchanged';
    }
    tx.set(ref, {buildId:build, reviewerUid:uid, decision:'approved',
      audioSha256:story.audioDelivery.audioSha256, contentSha256:story.contentSha256, reviewedAt:serverTimestamp()});
    return 'approved';
  });
}

async function publish(db, build, uid, expectedBuild = undefined) {
  return runTransaction(db, async tx => {
    const draft = (await tx.get(sourceRef(db, build))).data();
    const review = (await tx.get(reviewRef(db, build))).data();
    requireValue(draft && review?.decision === 'approved' && review.reviewerUid !== uid,
      'An explicit approval from a different reviewer is required.');
    const story = draft.story;
    requireValue(review.audioSha256 === story.audioDelivery.audioSha256
      && review.contentSha256 === story.contentSha256, 'Approval checksum mismatch.');
    checkAssets(story, await readParts(p => tx.get(p), db, build));
    const ref = doc(db, 'stories', story.storyId);
    const existing = (await tx.get(ref)).data();
    const published = {...story, humanApproved:true, approvalStatus:'approved_text',
      isActive:true, audioStatus:'ready'};
    if (existing?.audioDelivery?.buildId === build) {
      deepStrictEqual({...existing, isActive:true}, published, 'Published build content mismatch.');
      if (existing.isActive) return 'unchanged';
    } else if (existing) {
      requireValue(!existing.isActive && expectedBuild && existing.audioDelivery?.buildId === expectedBuild
        && story.revision > existing.revision, 'Existing publication would be overwritten.');
    } else {
      requireValue(expectedBuild === undefined, 'Expected previous publication does not exist.');
    }
    tx.set(ref, published);
    return 'published';
  });
}

async function unpublish(db, build) {
  return runTransaction(db, async tx => {
    const candidate = (await tx.get(sourceRef(db, build))).data();
    requireValue(candidate, 'Unknown build.');
    const ref = doc(db, 'stories', candidate.story.storyId);
    const live = (await tx.get(ref)).data();
    requireValue(live?.audioDelivery?.buildId === build, 'Publication changed; refusing to update.');
    if (!live.isActive) return 'unchanged';
    tx.update(ref, {isActive:false});
    return 'unpublished';
  });
}

async function setLibrary(db, enabled) {
  const publicationStatus = enabled ? 'approved' : 'draft';
  return runTransaction(db, async tx => {
    const ref = libraryRef(db);
    const existing = (await tx.get(ref)).data();
    const value = {schemaVersion:'yorisoi-story-data-v1', language:'ja-JP', publicationStatus};
    if (existing) {
      deepStrictEqual({...existing, publicationStatus}, value, 'Unknown catalog metadata; refusing to overwrite.');
      if (existing.publicationStatus === publicationStatus) return 'unchanged';
    }
    tx.set(ref, value);
    return publicationStatus;
  });
}

// Issue #47 can use the same identity, Firestore server read and whole-file
// digest contract. This helper verifies the bytes without constructing a player.
async function resolveMedia(db, story) {
  const build = story.audioDelivery.buildId;
  const parts = await readParts(getDocFromServer, db, build);
  return {mp3:checkAssets(story, parts), phonemes:parts.phonemes, envelope:parts.envelope};
}

async function main(argv) {
  const [action, target, ...args] = argv;
  const opts = new Map();
  for (let i=0; i<args.length; i+=2) {
    requireValue(['--confirm','--bundle','--previous-build','--project'].includes(args[i])
      && args[i+1] !== undefined && !opts.has(args[i]), 'Invalid options.');
    opts.set(args[i], args[i+1]);
  }
  requireValue(['register','approve','publish','unpublish','open-library','close-library'].includes(action)
    && ((action.endsWith('-library') && target === 'current') || buildPattern.test(target))
    && opts.get('--confirm') === `${action}:${target}`, 'Pass the explicit --confirm action:target.');
  const { initializeApp, deleteApp } = require('firebase/app');
  const { getAuth, signInWithCustomToken } = require('firebase/auth');
  const { getFirestore } = require('firebase/firestore');
  const config = JSON.parse(process.env.YORISOI_FIREBASE_CONFIG || '{}');
  requireValue(config.projectId && config.projectId === opts.get('--project') && config.apiKey,
    'Pass the exact project ID and external Firebase SDK configuration.');
  const token = process.env.YORISOI_STORY_CUSTOM_TOKEN;
  requireValue(token, 'Supply a custom token for the authorized operator.');
  let row, parts;
  if (action === 'register') {
    const bundle = opts.get('--bundle');
    requireValue(bundle, 'Pass --bundle for registration.');
    const plan = JSON.parse(execFileSync('python3', ['-B', resolve(__dirname, 'story_registration_plan.py'), bundle]));
    row = plan.stories.find(r => r.buildId === target);
    requireValue(row, 'Build not found in the verified input.');
    parts = localParts(bundle, row);
  }
  const app = initializeApp(config);
  try {
    const {user} = await signInWithCustomToken(getAuth(app), token);
    const db = getFirestore(app);
    const result = await ({
      register: () => register(db,row,parts,user.uid),
      approve: () => approve(db,target,user.uid),
      publish: () => publish(db,target,user.uid,opts.get('--previous-build')),
      unpublish: () => unpublish(db,target),
      'open-library': () => setLibrary(db,true),
      'close-library': () => setLibrary(db,false),
    })[action]();
    console.log(result);
  } finally { await deleteApp(app); }
}

module.exports = {register, approve, publish, unpublish, setLibrary, resolveMedia, hash};
if (require.main === module) {
  main(process.argv.slice(2)).catch(error => {
    console.error(error.code || error.message);
    process.exitCode = 1;
  });
}

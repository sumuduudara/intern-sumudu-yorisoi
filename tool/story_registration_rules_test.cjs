// Synthetic records and tones only. Run against the Firestore emulator.
const fs = require('node:fs');
const {execFileSync} = require('node:child_process');
const {resolve} = require('node:path');
const {test} = require('node:test');
const assert = require('node:assert/strict');
const {initializeTestEnvironment, assertSucceeds, assertFails} = require('@firebase/rules-unit-testing');
const {Bytes, collection, doc, getDoc, getDocs, query, setDoc, serverTimestamp, where, orderBy, limit} = require('firebase/firestore');
const {register, approve, publish, unpublish, setLibrary, resolveMedia, hash} = require('./story_registration.cjs');

const host = process.env.FIRESTORE_EMULATOR_HOST;
if (!/^127\.0\.0\.1:\d+$/.test(host || '')) throw new Error('Loopback emulator required.');
const port = Number(host.split(':')[1]);
const rules = fs.readFileSync(resolve(__dirname, '../firestore/story.rules'),'utf8');
const mapping = {sad:'cat', lonely:'cat', anxious:'rabbit', stressed:'rabbit', angry:'dog',
  happy:'dog', calm:'dolphin', other:'dolphin'};
const voices = {cat:'ずんだもん',rabbit:'雨晴はう',dog:'雀松朱司',dolphin:'白上虎太郎'};

function fixture(emotion, index, revision = 1) {
  const pet = mapping[emotion], sid = `${emotion}_${pet}_901`;
  const config = hash(`test:${sid}:${revision}`);
  const build = `${sid}_r${String(revision).padStart(3,'0')}_${config}`;
  const audio = execFileSync(process.env.YORISOI_FFMPEG || 'ffmpeg', [
    '-v','error','-f','lavfi','-i',`sine=frequency=${300+index*30+revision}:sample_rate=24000`,
    '-t','0.4','-c:a','libmp3lame','-b:a','96k','-id3v2_version','0','-f','mp3','pipe:1',
  ]);
  const id = {storyId:sid, revision, audioSha256:hash(audio)};
  const chunk = Math.ceil(audio.length/3);
  const parts = {mp3_0:audio.subarray(0,chunk), mp3_1:audio.subarray(chunk,chunk*2),
    mp3_2:audio.subarray(chunk*2), phonemes:Buffer.from(JSON.stringify({
      ...id,schemaVersion:'yorisoi-phoneme-timeline-v1', petType:pet, runs:[[9600,'pau','closed']],
    })), envelope:Buffer.from(JSON.stringify({
      ...id,schemaVersion:'yorisoi-speech-envelope-v1', durationMs:400, frameMs:40, levels:Array(10).fill(0),
    }))};
  const descriptors = Object.fromEntries(Object.entries(parts).map(([key,data])=>
    [key, {sizeBytes:data.length,sha256:hash(data)}]));
  const text='これは登録試験専用の合成原稿です。';
  const story={storyId:sid, revision, language:'ja-JP', emotion, petType:pet,
    title:'試験のお話', description:'試験専用の説明', storyText:text, duration:.4, audioSourceRevision:revision,
    isActive:false, humanApproved:false, approvalStatus:'draft', audioStatus:'in_review',
    contentSha256:hash(text), audioPath:null, audioUrl:null,imageUrl:null,createdAt:'2026-12-01T00:00:00Z',
    displayOrder:1, audioDelivery:{schemaVersion:'yorisoi-firestore-media-v1',buildId:build,
      configurationSha256:config,audioSha256:id.audioSha256,sizeBytes:audio.length,
      credit:`VOICEVOX:${voices[pet]}`,parts:descriptors}};
  return {entry:{buildId:build,story},parts,audio};
}

test('register, authorize and retrieve only published synthetic stories and media', async t => {
  const env=await initializeTestEnvironment({projectId:'demo-yorisoi-registration',
    firestore:{host:'127.0.0.1',port,rules}});
  const context=(uid,claim)=>env.authenticatedContext(uid,claim).firestore();
  const registerDb=context('registrar',{storyRegistrar:true});
  const reviewerDb=context('reviewer',{storyReviewer:true});
  const publisherDb=context('publisher',{storyPublisher:true});
  const reader=context('reader');
  const anonymous=env.unauthenticatedContext().firestore();
  const results=Object.entries(mapping).map(([emo],i)=>fixture(emo,i));
  const first=results[0];
  const build=first.entry.buildId;
  const media=(database, b=build, part='phonemes') => doc(database,'storyCandidates',b,'parts',part);
  const story=(database,id=first.entry.story.storyId)=>doc(database,'stories',id);
  const publishedFilter=(database, emotion, pet)=>query(collection(database,'stories'),
    ...Object.entries({emotion,petType:pet,language:'ja-JP',isActive:true,humanApproved:true,
      approvalStatus:'approved_text',audioStatus:'ready'}).map(([k,v])=>where(k,'==',v)),
    orderBy('displayOrder'),limit(10));
  try {
    await env.clearFirestore();
    await t.test('draft is immutable, private and idempotently registered', async()=>{
      await assertFails(register(reader,first.entry,first.parts,'reader'));
      assert.equal(await register(registerDb,first.entry,first.parts,'registrar'),'registered');
      assert.equal(await register(registerDb,first.entry,first.parts,'registrar'),'unchanged');
      await assertFails(getDoc(doc(reader,'storyCandidates',build)));
      await assertFails(getDoc(story(reader)));
      for(const part of Object.keys(first.parts)) await assertFails(getDoc(media(reader,build,part)));
      await assertFails(setDoc(media(registerDb),{blob:Bytes.fromUint8Array(first.parts.phonemes)}));
      await assert.rejects(register(registerDb,first.entry,{...first.parts,mp3_1:Buffer.from('bad')},'registrar'),/checksum/);
      await assert.rejects(register(registerDb,{...first.entry,story:{...first.entry.story,title:'別原稿'}},
        first.parts,'registrar'),/Conflicting/);
    });
    await t.test('unreviewed and reviewer-self publication fail at the backend', async()=>{
      const draft=(await getDoc(doc(reviewerDb,'storyCandidates',build))).data().story;
      const active={...draft,isActive:true,humanApproved:true,approvalStatus:'approved_text',audioStatus:'ready'};
      await assertFails(setDoc(story(publisherDb),active));
      await assert.rejects(publish(publisherDb,build,'publisher'),/explicit approval/);
      const self=context('registrar',{storyReviewer:true});
      await assertFails(setDoc(doc(self,'storyApprovals',build),{
        buildId:build,reviewerUid:'registrar',decision:'approved',reviewedAt:serverTimestamp(),
        audioSha256:draft.audioDelivery.audioSha256,contentSha256:draft.contentSha256,
      }));
      await assert.rejects(approve(registerDb,build,'registrar'),/different reviewer/);
      assert.equal(await approve(reviewerDb,build,'reviewer'),'approved');
      assert.equal(await approve(reviewerDb,build,'reviewer'),'unchanged');
      await assertFails(getDoc(media(reader)));
      await assertFails(getDoc(story(reader)));
      await assertFails(setDoc(story(context('reviewer',{storyPublisher:true})),active));
      await assertFails(setDoc(story(publisherDb),{...active,title:'すり替え'}));
    });
    await t.test('all eight categories resolve their exact MP3 and sidecars only after release', async()=>{
      for(const result of results.slice(1)){
        await register(registerDb,result.entry,result.parts,'registrar');
        await approve(reviewerDb,result.entry.buildId,'reviewer');
      }
      for(const result of results) await publish(publisherDb,result.entry.buildId,'publisher');
      assert.equal(await publish(publisherDb,build,'publisher'),'unchanged');
      await assertFails(getDoc(media(reader)));
      await assertFails(setLibrary(reader,true));
      await setLibrary(publisherDb,true);
      for(const result of results){
        const expected=result.entry.story;
        const match=await assertSucceeds(getDocs(publishedFilter(reader,expected.emotion,expected.petType)));
        assert.deepEqual(match.docs.map(d=>d.id),[expected.storyId]);
        const content=await resolveMedia(reader,match.docs[0].data());
        assert.deepEqual(content.mp3,result.audio);
        assert.deepEqual(content.phonemes,result.parts.phonemes);
        assert.deepEqual(content.envelope,result.parts.envelope);
      }
      await assertFails(getDoc(media(anonymous)));
      await assertFails(getDocs(collection(reader,'storyCandidates',build,'parts')));
      await assertFails(getDoc(doc(reader,'storyApprovals',build)));
      await assertFails(setDoc(media(reader),{}));
      await setLibrary(publisherDb,false);
      await assertFails(getDoc(media(reader)));
      await setLibrary(publisherDb,true);
    });
    await t.test('incomplete media cannot receive approval even with a reviewer claim', async()=>{
      const incomplete=fixture('happy',2,2);
      const {buildId,story:metadata}=incomplete.entry;
      const {Timestamp} = require('firebase/firestore');
      await assertSucceeds(setDoc(doc(registerDb,'storyCandidates',buildId),{
        registrarUid:'registrar', story:{...metadata,createdAt:Timestamp.fromDate(new Date(metadata.createdAt))},
      }));
      await assertFails(setDoc(doc(reviewerDb,'storyApprovals',buildId),{
        buildId, reviewerUid:'reviewer', decision:'approved', reviewedAt:serverTimestamp(),
        audioSha256:metadata.audioDelivery.audioSha256, contentSha256:metadata.contentSha256,
      }));
      await assert.rejects(approve(reviewerDb,buildId,'reviewer'),/part is missing/);
    });
    await t.test('explicit withdrawn prior build and newer revision are required for replacement', async()=>{
      const next=fixture('sad',0,2);
      await register(registerDb,next.entry,next.parts,'registrar');
      await approve(reviewerDb,next.entry.buildId,'reviewer');
      await assertFails(getDoc(media(reader,next.entry.buildId)));
      await assert.rejects(publish(publisherDb,next.entry.buildId,'publisher',build),/overwritten/);
      await unpublish(publisherDb,build);
      await assertFails(getDoc(media(reader)));
      await assert.rejects(publish(publisherDb,next.entry.buildId,'publisher'),/overwritten/);
      await publish(publisherDb,next.entry.buildId,'publisher',build);
      await assertFails(getDoc(media(reader,build)));
      await assertSucceeds(getDoc(media(reader,next.entry.buildId)));
      await assert.rejects(unpublish(publisherDb,build),/changed/);
    });
  } finally {
    await env.clearFirestore();
    await env.cleanup();
  }
});

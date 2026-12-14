const {test, before, after} = require('node:test');
const assert = require('node:assert/strict');
const {initializeTestEnvironment, assertFails} = require('@firebase/rules-unit-testing');
const {doc, getDoc, setDoc, updateDoc, writeBatch} = require('firebase/firestore');
const {initializeApp, deleteApp} = require('firebase-admin/app');
const {getFirestore} = require('firebase-admin/firestore');
const {applySteps, applyReward} = require('../transactions');

const projectId = 'demo-stepquest';
const endpoint = process.env.FIRESTORE_EMULATOR_HOST || '';
if (!/^(127\.0\.0\.1|localhost):\d+$/.test(endpoint)) throw Error('Start the local Firestore emulator first');
let env, app, db;
before(async () => {
  const [host, port] = endpoint.split(':');
  const rules = require('node:fs').readFileSync(require('node:path').join(__dirname, '../../firestore.rules'), 'utf8');
  env = await initializeTestEnvironment({projectId, firestore: {host, port: Number(port), rules}});
  await env.clearFirestore();
  app = initializeApp({projectId});
  db = getFirestore(app);
});
after(async () => { await env.cleanup(); await deleteApp(app); });

test('owners can submit immutable inputs and cannot edit protected game state', async () => {
  const client = env.authenticatedContext('alice').firestore();
  const profile = doc(client, 'users/alice');
  await setDoc(profile, {displayName: 'Alice', avatar: 'scout'});
  await assertFails(updateDoc(profile, {xp: 999}));
  await assertFails(updateDoc(profile, {displayName: '  '}));
  await assertFails(getDoc(doc(env.unauthenticatedContext().firestore(), 'users/alice')));
  await assertFails(getDoc(doc(env.authenticatedContext('bob').firestore(), 'users/alice')));
  await assertFails(setDoc(doc(client, 'users/bob/stepBatches/b'), {day:'2026-12-01', tracker:'a', steps:100}));
  await assertFails(setDoc(doc(client, 'users/alice/receipts/x'), {status: 'awarded'}));
  await assertFails(setDoc(doc(client, 'users/alice/rewardRequests/x'), {kind: 'gatekeeper', xpAward: 50}));
  const batch = doc(client, 'users/alice/stepBatches/b');
  await setDoc(batch, {day:'2026-12-01', tracker:'a', steps:100});
  await assertFails(updateDoc(batch, {steps:101}));
  await assertFails(getDoc(doc(client, 'guilds/g/scores/today')));
  await db.doc('guilds/g/members/alice').set({});
  await getDoc(doc(client, 'guilds/g/scores/today'));
});

async function request(user, collection, id, data) {
  const ref = user.collection(collection).doc(id);
  await ref.create(data);
  return ref.get();
}

test('step replay, device anchoring and concurrent spending preserve energy and inventory', async () => {
  const user = db.doc('users/walker');
  const yesterday = new Date(Date.now() - 86400000).toISOString().slice(0,10);
  const submit = (id, steps, tracker='phone') => request(user, 'stepBatches', id, {day:yesterday, tracker, steps});
  const first = await submit('a', 500);
  await applySteps(db, first);
  await applySteps(db, first);
  await applySteps(db, await submit('b', 150));
  assert.equal((await applySteps(db, await submit('c', 800, 'other'))).status, 'different-tracker');
  assert.equal((await user.collection('days').doc(yesterday).get()).get('steps'), 500);
  await user.set({xp:99}, {merge:true});
  const spends = await Promise.all(['a','b'].map(id => request(user, 'rewardRequests', id, {kind:'gatekeeper'})));
  const results = await Promise.all(spends.map(s => applyReward(db, s)));
  assert.deepEqual(results.map(r => r.status).sort(), ['awarded','insufficient-energy']);
  await Promise.all(spends.map(s => applyReward(db, s)));
  const profile = (await user.get()).data();
  assert.deepEqual([profile.xp, profile.energy, profile.level, profile.attack], [109,0,2,2]);
  assert.equal((await user.collection('inventory').doc('rune').get()).get('count'), 1);
});

test('daily claims enforce UTC expiry and target and score once under contention', async () => {
  const user = db.doc('users/quester');
  const day = new Date().toISOString().slice(0,10);
  const claim = (id, date=day) => request(user, 'rewardRequests', id, {kind:'daily', day:date});
  await user.set({guildId:'g'});
  await db.doc('guilds/g/members/quester').set({});
  await user.collection('quests').doc(day).set({target:500});
  const total = user.collection('days').doc(day);
  await total.set({steps:499});
  assert.equal((await applyReward(db, await claim('short'))).status, 'short-of-target');
  assert.equal((await applyReward(db, await claim('expired','2000-01-01'))).status, 'expired');
  await total.update({steps:500});
  const claims = await Promise.all([claim('left'),claim('right')]);
  const outcomes = await Promise.all(claims.map(s => applyReward(db, s)));
  assert.deepEqual(outcomes.map(r => r.status).sort(), ['already-claimed','awarded']);
  assert.equal((await user.get()).get('xp'), 20);
  assert.equal((await db.doc('guilds/g/scores/' + day + '_quester').get()).get('points'), 1);
});

test('daily assignment uses the previous seven UTC dates and survives retries, rest and timezone changes', async () => {
  const user = db.doc('users/assignment');
  const now = new Date();
  const day = now.toISOString().slice(0, 10);
  const prior = n => new Date(now.getTime() - n * 86400000).toISOString().slice(0, 10);
  for (const [offset, steps] of [[8,100],[7,1200],[4,1350],[1,1500],[0,40000]]) {
    await user.collection('days').doc(prior(offset)).set({steps});
  }
  const input = {kind:'assign', day, cap:2000, consent:true, rest:false};
  const client = env.authenticatedContext('assignment').firestore();
  await setDoc(doc(client,user.path+'/rewardRequests/first'),input);
  const first = await user.collection('rewardRequests').doc('first').get();
  await applyReward(db, first);
  const quest = user.collection('quests').doc(day);
  assert.equal((await quest.get()).get('target'),1000);
  await user.collection('days').doc(prior(1)).set({steps:50000});
  await applyReward(db,await request(user,'rewardRequests','retry',{...input,cap:500}));
  assert.equal((await quest.get()).get('target'),1000);
  await applyReward(db,await request(user,'rewardRequests','rest',{...input,rest:true}));
  assert.equal((await quest.get()).get('kind'),'rest');
  await applyReward(db,first);
  assert.equal((await quest.get()).get('kind'),'rest');
  const next = new Date(day+'T00:00:00Z').getTime()+86400000;
  const {Timestamp} = require('firebase-admin/firestore');
  const midnight = {ref:user.collection('rewardRequests').doc('midnight'),id:'midnight',
    createTime:Timestamp.fromMillis(next),data:()=>({kind:'daily',day})};
  const originalTimezone = process.env.TZ;
  try {
    for (const [index, timezone] of ['Pacific/Honolulu','Pacific/Kiritimati'].entries()) {
      process.env.TZ = timezone;
      const key = 'boundary' + index;
      const boundary = {...midnight, id:key, ref:user.collection('rewardRequests').doc(key)};
      assert.equal((await applyReward(db,boundary)).status,'expired');
    }
  } finally {
    if (originalTimezone === undefined) delete process.env.TZ;
    else process.env.TZ = originalTimezone;
  }
});

test('ProgressionRestore: abort before commit leaves no partial reward; retry commits it once', async () => {
  const user = db.doc('users/restore');
  await user.set({energy:500,xp:99,level:1,attack:1});
  const req = await request(user,'rewardRequests','restore',{kind:'gatekeeper'});
  const interrupted = {runTransaction:callback => db.runTransaction(async tx => {
    await callback(tx);
    throw Error('simulated interruption before commit');
  })};
  await assert.rejects(applyReward(interrupted,req),/simulated interruption/);
  assert.deepEqual((await user.get()).data(),{energy:500,xp:99,level:1,attack:1});
  const rune = user.collection('inventory').doc('rune');
  const receipt = user.collection('receipts').doc('reward_restore');
  assert.equal((await rune.get()).exists,false);
  assert.equal((await receipt.get()).exists,false);
  await applyReward(db,req);
  await applyReward(db,req);
  const [profile,item,result] = await db.getAll(user,rune,receipt);
  assert.deepEqual(profile.get('progression'),{xp:109,level:2,attack:2,runes:item.get('count'),receipt:result.id});
  assert.equal(item.get('count'),1);
  assert.equal(result.get('status'),'awarded');
});

test('a sensor warning persists across later batches and overrides an unclaimed walking assignment', async () => {
  const user = db.doc('users/warning');
  const day = new Date().toISOString().slice(0, 10);
  const batch = {tracker:'phone',day,steps:750,complete:false,anomaly:true};
  const owner = env.authenticatedContext('warning').firestore();
  await setDoc(doc(owner,user.path+'/stepBatches/warning'),batch);
  await applySteps(db,await user.collection('stepBatches').doc('warning').get());
  await applySteps(db,await request(user,'stepBatches','later',{tracker:'phone',day,steps:800}));
  const daily = await user.collection('days').doc(day).get();
  assert.equal(daily.get('complete'),false);
  assert.equal(daily.get('anomaly'),true);
  const quest = user.collection('quests').doc(day);
  await quest.set({day,kind:'walk',target:500,claimed:false});
  const claim = await request(user,'rewardRequests','claim',{kind:'daily',day});
  assert.equal((await applyReward(db,claim)).status,'counter-needs-review');
  await applyReward(db,await request(user,'rewardRequests','assign',{kind:'assign',day,cap:2000,consent:true,rest:false}));
  assert.equal((await quest.get()).get('kind'),'rest');
});


test('EncounterReplay: a retry returns the original receipt and ignores later level changes', async () => {
  const user = db.doc('users/encounter-review');
  await user.set({xp:99,level:1,energy:500});
  const forged = await request(user,'rewardRequests','forged',{kind:'gatekeeper',xpAward:500});
  assert.equal((await applyReward(db,forged)).status,'invalid-request');
  const req = await request(user,'rewardRequests','gate',{kind:'gatekeeper'});
  const original = await applyReward(db,req);
  assert.deepEqual(original.encounter,{rule:'gatekeeper-v1',levelBefore:1,energySpent:500});
  assert.deepEqual(await applyReward(db,req),original);
  assert.deepEqual([original.xpAward,original.runesAwarded,original.level],[10,1,2]);
  assert.equal((await user.get()).get('energy'),0);
});


test('a rest quest advances the story once without awarding guild points or walking XP', async () => {
  const user = db.doc('users/rest-player');
  const day = new Date().toISOString().slice(0,10);
  await user.set({xp:99,guildId:'camp'});
  await db.doc('guilds/camp/members/rest-player').set({});
  await applyReward(db, await request(user,'rewardRequests','rest',{kind:'assign',day,rest:true,consent:false,cap:400}));
  const claim = await request(user,'rewardRequests','done',{kind:'daily',day});
  assert.equal((await applyReward(db,claim)).status,'rest-completed');
  await applyReward(db,claim);
  assert.equal((await applyReward(db,await request(user,'rewardRequests','again',{kind:'daily',day}))).status,'already-claimed');
  const profile = await user.get();
  assert.deepEqual([profile.get('restDaysCompleted'),profile.get('xp')],[1,99]);
  assert.equal((await db.doc('guilds/camp/scores/'+day+'_rest-player').get()).exists,false);
});


test('server pace check quarantines a spike and prevents spending or claiming its steps', async () => {
  const {Timestamp} = require('firebase-admin/firestore');
  const user = db.doc('users/pace');
  const day = '2026-12-10';
  const start = Date.parse(day + 'T00:00:00Z');
  function batch(id, steps, seconds) {
    const data = {tracker:'phone', day, steps};
    return {id, ref:user.collection('stepBatches').doc(id), data:()=>data,
      get:key=>data[key], createTime:Timestamp.fromMillis(start + seconds * 1000)};
  }
  assert.equal((await applySteps(db,batch('zero',0,0))).credited,0);
  assert.equal((await applySteps(db,batch('normal',100,20))).credited,100);
  assert.equal((await applySteps(db,batch('delayed',20,10))).credited,0);
  assert.equal((await applySteps(db,batch('burst',250,20))).credited,150);
  const spike = batch('spike',500,21);
  assert.equal((await applySteps(db,spike)).status,'counter-needs-review');
  assert.equal((await applySteps(db,spike)).credited,0);
  assert.equal((await applySteps(db,batch('retry',500,3600))).credited,0);
  const daily = await user.collection('days').doc(day).get();
  assert.equal(daily.get('steps'),250);
  assert.equal(daily.get('anomaly'),true);
  assert.equal((await user.get()).get('energy'),250);
  const spend = await request(user,'rewardRequests','spend',{kind:'gatekeeper'});
  assert.equal((await applyReward(db,spend)).status,'insufficient-energy');
  assert.equal((await applySteps(db,batch('old',1000,8*86400))).status,'expired');
});

test('a first reading cannot exceed the time available since UTC midnight', async () => {
  const user = db.doc('users/first-spike');
  const data = {day:'2026-12-11',steps:100000,tracker:'phone'};
  const sample = await request(user,'stepBatches','first',data);
  const first = {ref:sample.ref,id:sample.id,data:()=>data,get:key=>data[key],
    createTime:require('firebase-admin/firestore').Timestamp.fromDate(new Date('2026-12-11T00:00:05Z'))};
  assert.equal((await applySteps(db,first)).credited,0);
  assert.equal((await user.get()).exists,false);
});

const {applyGuild}=require('../guilds');
test('GuildRace: invitations, membership, simultaneous five-point unlock, rotation and leaving',async()=>{
  const day=new Date().toISOString().slice(0,10);
  const users=Array.from({length:6},(_,i)=>db.doc('users/guild-player-'+i));
  for(const [i,user] of users.entries())await user.set({displayName:'Player '+i,avatar:'scout'});
  const create=await request(users[0],'guildRequests','create',{action:'createGuild',name:'Dawnward'});
  const created=await applyGuild(db,create);assert.equal(created.status,'created');assert.deepEqual(await applyGuild(db,create),created);
  const guild=db.doc('guilds/'+created.guildId);const code=(await guild.get()).get('inviteCode');
  for(const user of users.slice(1))assert.equal((await applyGuild(db,await request(user,'guildRequests','join',{action:'joinGuild',code}))).status,'joined');
  assert.equal((await guild.get()).get('memberCount'),6);
  for(const user of users){
    assert.equal((await user.get()).get('guildId'),guild.id);
    assert.equal((await guild.collection('members').doc(user.id).get()).exists,true);
    await user.collection('quests').doc(day).set({day,kind:'walk',target:500,claimed:false});
    await user.collection('days').doc(day).set({steps:user.id.endsWith('0')?50000:500});
  }
  const claims=await Promise.all(users.slice(0,5).map(u=>request(u,'rewardRequests','claim',{kind:'daily',day})));
  const outcomes=await Promise.all(claims.map(s=>applyReward(db,s)));
  assert.ok(outcomes.every(o=>o.status==='awarded'));
  await Promise.all(claims.map(s=>applyReward(db,s)));
  const scores=await guild.collection('scores').where('day','==',day).get();
  assert.equal(scores.size,5);assert.ok(scores.docs.every(s=>s.get('points')===1));
  for(const u of users.slice(0,5))assert.equal((await u.collection('inventory').doc('guild-'+day).get()).get('name'),'Dawnkeeper cloak');
  assert.equal((await users[5].collection('inventory').doc('guild-'+day).get()).exists,false);
  await applyReward(db,await request(users[5],'rewardRequests','claim',{kind:'daily',day}));
  assert.equal((await users[5].collection('inventory').doc('guild-'+day).get()).exists,true);
  assert.equal((await guild.collection('days').doc(day).get()).get('points'),6);
  assert.equal((await applyGuild(db,await request(users[1],'guildRequests','forged-rotate',{action:'rotateInvite'}))).status,'rejected');
  assert.equal((await applyGuild(db,await request(users[0],'guildRequests','rotate',{action:'rotateInvite'}))).status,'rotated');
  assert.equal((await db.doc('guildInvites/'+code).get()).exists,false);
  assert.equal((await applyGuild(db,await request(users[0],'guildRequests','leave',{action:'leaveGuild'}))).status,'left');
  assert.equal((await guild.collection('members').doc(users[0].id).get()).exists,false);
  assert.equal((await users[0].get()).get('guildId'),null);
  assert.equal((await guild.get()).get('ownerId'),users[1].id);
  await applyGuild(db,await request(users[0],'guildRequests','new-guild',{action:'createGuild',name:'New guild'}));
  assert.equal((await applyReward(db,await request(users[0],'rewardRequests','another-claim',{kind:'daily',day}))).status,'already-claimed');
});

test('guild request rules forbid foreign requests, direct membership and score tampering',async()=>{
 const client=env.authenticatedContext('guild-owner').firestore();
 const ref=doc(client,'users/guild-owner/guildRequests/create');
 await setDoc(ref,{action:'createGuild',name:'Dawnward'});
 await assertFails(updateDoc(ref,{name:'Other'}));
 await assertFails(setDoc(doc(client,'users/other/guildRequests/create'),{action:'createGuild',name:'Other'}));
 await assertFails(setDoc(doc(client,'guilds/private/members/guild-owner'),{displayName:'Fake'}));
 await assertFails(setDoc(doc(client,'guilds/private/scores/forged'),{day:'2026-12-12',uid:'guild-owner',points:999}));
 await assertFails(getDoc(doc(client,'guildInvites/000000000000')));
});


test('CharacterOwnership: profile rename updates the member label atomically without granting membership',async()=>{
 const uid='rename-member';const user=db.doc('users/'+uid);
 await user.set({displayName:'Before',avatar:'scout',guildId:'rename-guild',energy:500});
 await db.doc('guilds/rename-guild/members/'+uid).set({displayName:'Before'});
 const client=env.authenticatedContext(uid).firestore();
 const profile=doc(client,user.path);const member=doc(client,'guilds/rename-guild/members/'+uid);
 const batch=writeBatch(client);batch.update(profile,{displayName:'After',avatar:'knight'});batch.update(member,{displayName:'After'});await batch.commit();
 assert.equal((await getDoc(member)).get('displayName'),'After');assert.equal((await user.get()).get('energy'),500);
 await assertFails(updateDoc(member,{displayName:'Impersonated'}));
 await assertFails(updateDoc(member,{role:'owner'}));
});

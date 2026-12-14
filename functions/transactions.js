const {selectChallenge} = require('./challenge');

// The request's Firestore creation time is stable across trigger retries.
function utcDay(request) {
  return request.createTime.toDate().toISOString().slice(0, 10);
}

function validDay(day) {
  if (typeof day !== 'string' || !/^\d{4}-\d{2}-\d{2}$/.test(day)) return false;
  const date = new Date(day + 'T00:00:00Z');
  return Number.isFinite(date.getTime()) && date.toISOString().startsWith(day);
}

function once(db, request, prefix, process) {
  const user = request.ref.parent.parent;
  const receipt = user.collection('receipts').doc(prefix + '_' + request.id);
  return db.runTransaction(async tx => {
    const existing = await tx.get(receipt);
    if (existing.exists) return existing.data();
    const result = await process(tx, user);
    const recorded = {...result, requestTime: request.createTime, version: 1};
    tx.create(receipt, recorded);
    return recorded;
  });
}

const dayMillis = 86400000;
const stepsPerSecond = 5;
const batchAllowance = 150;

// Use Firestore creation time, never a client-provided clock. Carry only
// unused burst allowance forward so frequent uploads cannot reset it.
function checkPace(daily, day, requestTime, delta) {
  const start = Date.parse(day + 'T00:00:00Z');
  const received = Math.min(requestTime.toMillis(), start + dayMillis);
  const previous = daily.get('checkedAtMillis') ?? start;
  const elapsed = Math.max(0, received - previous);
  const allowance = daily.get('allowance') ?? batchAllowance;
  const available = allowance + Math.floor(elapsed * stepsPerSecond / 1000);
  return {
    flagged: delta > available,
    checkedAtMillis: Math.max(previous, received),
    allowance: Math.min(batchAllowance, available - delta),
  };
}

function applySteps(db, request) {
  return once(db, request, 'steps', async (tx, user) => {
    const { tracker, day, steps } = request.data();
    if (!validDay(day) || day > utcDay(request) || !Number.isSafeInteger(steps)
        || steps < 0 || steps > 100000 || typeof tracker !== 'string'
        || !/^[\w-]{1,100}$/.test(tracker)) return {status: 'invalid-batch'};
    const age = Date.parse(utcDay(request)) - Date.parse(day);
    if (age > 7 * dayMillis) return {status: 'expired'};
    const dayRef = user.collection('days').doc(day);
    const [profile, daily] = await tx.getAll(user, dayRef);
    if (profile.get('tracker') && profile.get('tracker') !== tracker) {
      return {status: 'different-tracker'};
    }
    const previous = daily.get('steps') ?? 0;
    const credited = Math.max(0, steps - previous);
    const pace = checkPace(daily, day, request.createTime, credited);
    const dayUpdate = {};
    if (request.get('complete') === false) dayUpdate.complete = false;
    if (daily.get('anomaly') || request.get('anomaly') || pace.flagged) {
      tx.set(dayRef, {...dayUpdate, anomaly: true}, {merge: true});
      return {status: 'counter-needs-review', day, credited: 0};
    }
    if (credited > 0 || !daily.exists) {
      dayUpdate.steps = previous + credited;
      dayUpdate.checkedAtMillis = pace.checkedAtMillis;
      dayUpdate.allowance = pace.allowance;
      tx.set(user, {tracker, energy: (profile.get('energy') ?? 0) + credited}, {merge: true});
    }
    if (Object.keys(dayUpdate).length === 0) return {status: 'accepted', day, credited};
    tx.set(dayRef, dayUpdate, {merge: true});
    return {status: 'accepted', day, credited};
  });
}

async function assignDaily(tx, user, request) {
  const {day, cap, rest, consent} = request.data();
  if (day !== utcDay(request)) return {status: 'expired'};
  if (!Number.isInteger(cap) || cap < 0 || cap > 100000 ||
      typeof rest !== 'boolean' || typeof consent !== 'boolean') return {status: 'invalid-request'};
  const ref = user.collection('quests').doc(day);
  const [existing, today] = await tx.getAll(ref, user.collection('days').doc(day));
  const anomaly = today.get('anomaly') === true;
  if (existing.exists && (existing.get('claimed') || existing.get('kind') === 'rest' ||
      (!rest && consent && !anomaly))) return {status: 'assigned', day};
  const midnight = Date.parse(day + 'T00:00:00Z');
  const days = Array.from({length: 7}, (_, i) => {
    const date = new Date(midnight - (i + 1) * 86400000).toISOString().slice(0, 10);
    return user.collection('days').doc(date);
  });
  const history = await tx.getAll(...days);
  const past = await tx.get(user.collection('quests').where('day', '<', day)
    .orderBy('day', 'desc').limit(3));
  const outcomes = past.docs.map(q => q.get('claimed') ? 'success' : q.get('target') > 0 ? 'missed' : 'rest');
  const quest = selectChallenge({days: history.map(d => d.data()), outcomes, cap, rest, consent, anomaly});
  tx.set(ref, {...quest, cap, claimed: false, day});
  return {status: 'assigned', day};
}

function applyReward(db, request) {
  return once(db, request, 'reward', async (tx, user) => {
    const input = request.data();
    if (input.kind === 'assign') return assignDaily(tx, user, request);
    const profile = await tx.get(user);
    const xp = profile.get('xp') ?? 0;
    const energy = profile.get('energy') ?? 0;
    let xpAward;
    let encounter;
    const rune = user.collection('inventory').doc('rune');
    const inventory = await tx.get(rune);
    let runes = inventory.get('count') ?? 0;
    if (input.kind === 'gatekeeper' && Object.keys(input).length === 1) {
      // Gatekeeper v1 has the same reward at every player level.
      const levelBefore = profile.get('level') ?? 1 + Math.floor(xp / 100);
      encounter = {rule: 'gatekeeper-v1', levelBefore, energySpent: 500};
      if (energy < 500) return {status: 'insufficient-energy'};
      runes += 1;
      tx.set(rune, {count: runes});
      tx.set(user, {energy: energy - 500}, {merge: true});
      xpAward = 10;
    } else if (input.kind === 'daily' && Object.keys(input).length === 2) {
      const day = utcDay(request);
      if (input.day !== day) return {status: 'expired'};
      const quest = user.collection('quests').doc(day);
      const [assignment, daily] = await tx.getAll(quest, user.collection('days').doc(day));
      if (assignment.get('kind') === 'rest') {
        if (assignment.get('claimed')) return {status: 'already-claimed'};
        tx.update(quest, {claimed: true});
        tx.set(user, {restDaysCompleted: (profile.get('restDaysCompleted') ?? 0) + 1}, {merge: true});
        return {status: 'rest-completed', day};
      }
      if (daily.get('anomaly') === true) return {status: 'counter-needs-review'};
      if (!assignment.exists || !Number.isSafeInteger(assignment.get('target'))
          || assignment.get('target') <= 0) return {status: 'no-walking-quest'};
      if (assignment.get('claimed')) return {status: 'already-claimed'};
      if ((daily.get('steps') ?? 0) < assignment.get('target')) return {status: 'short-of-target'};
      const guildId = profile.get('guildId');
      if (guildId) {
        const guild = db.collection('guilds').doc(guildId);
        const membership = await tx.get(guild.collection('members').doc(user.id));
        if (membership.exists) {
          // Read today's shared aggregate before writing so simultaneous claims
          // serialize at the threshold. Existing score documents support migration.
          const aggregate = guild.collection('days').doc(day);
          await tx.get(aggregate);
          const existingScores = await tx.get(guild.collection('scores').where('day', '==', day));
          const contributors = new Set(existingScores.docs.filter(d => d.get('points') === 1).map(d => d.get('uid')));
          contributors.add(user.id);
          tx.set(guild.collection('scores').doc(day + '_' + user.id), {day, uid: user.id, points: 1});
          tx.set(aggregate, {day, points: contributors.size});
          if (contributors.size >= 5) {
            for (const uid of contributors) {
              tx.set(db.collection('users').doc(uid).collection('inventory').doc('guild-' + day),
                {name: 'Dawnkeeper cloak', kind: 'cosmetic', day, guildId});
            }
          }
        }
      }
      tx.update(quest, {claimed: true});
      xpAward = 20;
    } else {
      return {status: 'invalid-request'};
    }
    const nextXp = xp + xpAward;
    const level = 1 + Math.floor(nextXp / 100);
    const progression = {xp: nextXp, level, attack: level, runes, receipt: 'reward_' + request.id};
    tx.set(user, {xp: nextXp, level, attack: level, progression}, {merge: true});
    return {status: 'awarded', kind: input.kind, xpAward, level,
      ...(encounter && {encounter}), runesAwarded: input.kind === 'gatekeeper' ? 1 : 0};
  });
}

module.exports = {applySteps, applyReward, once};

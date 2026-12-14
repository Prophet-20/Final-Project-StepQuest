const {test} = require('node:test');
const assert = require('node:assert/strict');
const {selectChallenge} = require('../challenge');

test('BalanceReplay: frozen next-day outcomes are used for scoring only', t => {
  const fixtures = [
    {name:'steady', steps:[1200,1350,1500], next:1100, target:1000},
    {name:'lower activity', steps:[600,700,800], next:650, target:500},
    {name:'two misses', steps:[1400,1600,1800], misses:2, next:1050, target:1000},
    {name:'short history', steps:[1300,1500], target:0},
    {name:'flagged spike', steps:[1000,1100,1200], anomaly:true, target:0},
    {name:'400-step cap', steps:[1200,1350,1500], cap:400, target:0},
  ];
  for (const fixed of [false,true]) {
    let assigned = 0, completed = 0, rest = 0, overCap = 0, flaggedWalks = 0;
    for (const f of fixtures) {
      const cap = f.cap ?? 2000;
      const quest = selectChallenge({days:f.steps.map(steps => ({steps})),
        outcomes:f.misses ? ['missed','success','missed'] : ['success','success','success'],
        consent:true, anomaly:f.anomaly, cap}, fixed);
      if (!fixed) assert.equal(quest.target, f.target, f.name);
      if (quest.kind === 'rest') rest++;
      else {assigned++; if (quest.target <= f.next) completed++;}
      if (quest.target > cap) overCap++;
      if (f.anomaly && quest.target > 0) flaggedWalks++;
    }
    assert.deepEqual([completed,assigned,rest,overCap,flaggedWalks], [fixed ? 2 : 3,3,3,0,0]);
    t.diagnostic(`${fixed ? 'Fixed' : 'Adaptive'}: ${completed}/${assigned} completed, ${rest} rest, ${overCap} above cap, ${flaggedWalks} flagged walks`);
  }
});

test('selection respects rest, consent, completed valid days and cap boundaries', () => {
  const input = {days:[500,1000,2000,2000].map(steps => ({steps})), outcomes:[], cap:2000, consent:true};
  assert.equal(selectChallenge(input).target, 1500);
  assert.equal(selectChallenge({...input,cap:1499}).target, 1000);
  for (const override of [{rest:true},{consent:false},{anomaly:true},
    {days:[{steps:999,complete:false},{steps:2000,valid:false},{steps:500}]}]) {
    const quest = selectChallenge({...input,...override});
    assert.equal(quest.kind,'rest');
    assert.equal(quest.confident,false);
  }
});

test('a measured zero counts toward the median, a missing reading does not', () => {
  const input = {outcomes:[],cap:2000,consent:true};
  const history = [{steps:600},{steps:1200}];
  assert.equal(selectChallenge({...input,days:[...history,undefined]}).kind,'rest');
  assert.equal(selectChallenge({...input,days:[...history,{steps:0}]}).target,500);
});

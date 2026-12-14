// The caller supplies at most seven completed UTC dates and three previous outcomes.
function selectChallenge({days, outcomes, cap, rest, consent, anomaly}, fixed = false) {
  const totals = days.filter(day => day && day.valid !== false && day.complete !== false
    && !day.anomaly && Number.isSafeInteger(day.steps) && day.steps >= 0)
    .map(day => day.steps).sort((a, b) => a - b);
  function restQuest(reason) {
    return {kind: 'rest', target: 0, reason, confident: false};
  }
  if (rest) return restQuest('You chose a rest quest.');
  if (!consent) return restQuest('Activity tracking is off.');
  if (anomaly) return restQuest('Today’s counter needs review.');
  if (totals.length < 3) return restQuest('Fewer than three valid days of activity.');
  const middle = Math.floor(totals.length / 2);
  const median = totals.length % 2 ? totals[middle] : (totals[middle - 1] + totals[middle]) / 2;
  const missed = outcomes.filter(value => value === 'missed').length >= 2;
  const suggestion = fixed ? 1000 : median * (missed ? 0.75 : 1);
  const limit = Math.min(suggestion, cap);
  const target = [2000, 1500, 1000, 500].find(value => value <= limit);
  if (!target) return restQuest('Your activity range or chosen maximum is below 500 steps.');
  let reason = fixed ? 'Fixed 1,000-step baseline.' : `Recent median: ${median} steps.`;
  if (missed && !fixed) reason += ' Reduced by 25% after two missed quests.';
  if (cap < suggestion) reason += ` Limited by your ${cap}-step maximum.`;
  return {kind: 'walk', target, reason, confident: true};
}

module.exports = {selectChallenge};

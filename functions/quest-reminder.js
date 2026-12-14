// Run with Application Default Credentials from a trusted operator environment.
// Validation is the default. Send only to the public, opt-in topic.
const {initializeApp} = require('firebase-admin/app');
const {getMessaging} = require('firebase-admin/messaging');
const message = {
  topic: 'public_quests',
  notification: {title: 'StepQuest', body: 'Check your daily quest at the north gate.'},
  data: {route: 'stepquest://quest'},
  android: {ttl: 3600000, collapseKey: 'daily-quest'},
};
module.exports = {message};
if (require.main === module) {
  initializeApp({projectId: 'stepquest-gsu-bc26'});
  const dryRun = process.argv[2] !== '--send';
  getMessaging().send(message, dryRun)
    .then(() => console.log(dryRun ? 'Reminder validated. Nothing sent.' : 'Reminder sent.'))
    .catch(error => { console.error(error.code); process.exitCode = 1; });
}

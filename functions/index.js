const { initializeApp } = require('firebase-admin/app');
const { getFirestore } = require('firebase-admin/firestore');
const { onDocumentCreated } = require('firebase-functions/v2/firestore');
const { applySteps, applyReward } = require('./transactions');

initializeApp();

function onRequest(collection, handler) {
  return onDocumentCreated({
    document: `users/{uid}/${collection}/{key}`, retry: true,
  }, event => handler(getFirestore(), event.data));
}

exports.processStepBatch = onRequest('stepBatches', applySteps);
exports.processRewardRequest = onRequest('rewardRequests', applyReward);

const { applyGuild } = require('./guilds');
exports.processGuildRequest = onRequest('guildRequests', applyGuild);

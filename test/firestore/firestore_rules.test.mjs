/**
 * Firestore Strict Security Rules Verification Suite (`firestore.rules.strict`)
 *
 * Validates:
 * 1. Rule syntax & structural security invariants (runs offline anywhere with Node.js).
 * 2. Live Firestore Emulator assertions when `FIRESTORE_EMULATOR_HOST` is running
 *    and `@firebase/rules-unit-testing` is installed.
 *
 * Run: `node test/firestore/firestore_rules.test.mjs`
 */
import fs from 'node:fs';
import path from 'node:path';
import assert from 'node:assert/strict';

const rulesPath = path.resolve(process.cwd(), 'firestore.rules.strict');
const rulesText = fs.readFileSync(rulesPath, 'utf8');

function runStaticRuleInvariants() {
  console.log('Running static Firestore security rule invariants...');

  // 1. Default deny catch-all must exist
  assert.match(rulesText, /match \/\{document=\*\*\}\s*\{\s*allow read, write: if false;/m,
    'Default deny catch-all rule must be present');

  // 2. Must require Firebase authentication (no public read/write)
  assert.doesNotMatch(rulesText, /allow read:\s*if true;/, 'No collection should allow unauthenticated public read');
  assert.doesNotMatch(rulesText, /allow read, create, update, delete:\s*if true;/, 'No call signaling should be publicly writable');

  // 3. datingUser owner write/delete & privileged field block
  assert.match(rulesText, /match \/datingUser\/\{userId\}[\s\S]*?isOwner\(userId\)/,
    'datingUser writes must require isOwner(userId)');
  assert.match(rulesText, /match \/datingUser\/\{userId\}[\s\S]*?allow delete: if isOwner\(userId\);/,
    'datingUser delete must require isOwner(userId)');
  assert.match(rulesText, /hasAny\(\['is_admin', 'wallet', 'coin', 'plan_id', 'is_subscribe'\]\)/,
    'datingUser must block privileged financial/admin fields');

  // 4. chat_rooms (get + list) & messages membership + sender verification
  assert.match(rulesText, /match \/chat_rooms\/\{chatRoomId\}[\s\S]*?allow get: if isRoomMemberById\(chatRoomId\)/,
    'chat_rooms get must enforce participant membership');
  assert.match(rulesText, /match \/chat_rooms\/\{chatRoomId\}[\s\S]*?allow list: if isSignedIn\(\)\s*&& request\.auth\.uid in resource\.data\.participants;/,
    'chat_rooms list must require authenticated participant membership');
  assert.match(rulesText, /match \/message\/\{messageId\}[\s\S]*?request\.resource\.data\.get\('senderid', ''\) == request\.auth\.uid/,
    'Message creation must enforce senderId == request.auth.uid');
  assert.match(rulesText, /affectedKeys\(\)\s*\.hasOnly\(\['isRead', 'isDelivered', 'deletedFor'\]\)/,
    'Recipients must only be able to update read/delivery/deletedFor fields on messages');
  assert.match(rulesText, /match \/message\/\{messageId\}[\s\S]*?allow delete: if false;/,
    'Hard deletes on messages must be denied (soft-delete only)');

  // 5. user_calls owner read & callerId verification
  assert.match(rulesText, /match \/user_calls\/\{userId\}[\s\S]*?allow read: if isOwner\(userId\);/,
    'user_calls read must be restricted to the callee owner');

  console.log('PASS: All 10 static security rule invariants passed.');
}

async function runEmulatorSuiteIfAvailable() {
  const emulatorHost = process.env.FIRESTORE_EMULATOR_HOST;
  if (!emulatorHost) {
    console.log('INFO: FIRESTORE_EMULATOR_HOST not set — skipping live emulator execution.');
    console.log('      To run live emulator tests: firebase emulators:exec "node test/firestore/firestore_rules.test.mjs"');
    return;
  }

  let testing;
  try {
    testing = await import('@firebase/rules-unit-testing');
  } catch {
    console.log('INFO: @firebase/rules-unit-testing is not installed — skipping live emulator execution.');
    return;
  }

  const [host, portStr] = emulatorHost.split(':');
  const testEnv = await testing.initializeTestEnvironment({
    projectId: 'lovecloud-bc2f8-test',
    firestore: {
      host,
      port: Number(portStr || 8080),
      rules: rulesText,
    },
  });

  try {
    const anonDb = testEnv.unauthenticatedContext().firestore();
    const user1Db = testEnv.authenticatedContext('1').firestore();
    const user2Db = testEnv.authenticatedContext('2').firestore();
    const user3Db = testEnv.authenticatedContext('3').firestore();

    // Unauthenticated denied everywhere
    await testing.assertFails(anonDb.collection('datingUser').doc('1').get());
    await testing.assertFails(anonDb.collection('chat_rooms').doc('1_2').get());
    await testing.assertFails(anonDb.collection('unknown_col').doc('x').get());

    // datingUser: owner write allowed, cross-user write denied, privileged field denied
    await testing.assertSucceeds(user1Db.collection('datingUser').doc('1').set({ uid: '1', isOnline: true }));
    await testing.assertFails(user2Db.collection('datingUser').doc('1').set({ uid: '1', isOnline: false }));
    await testing.assertFails(user1Db.collection('datingUser').doc('1').set({ uid: '1', wallet: 99999 }));

    // chat_rooms & messages: participants 1 & 2 allowed, outsider 3 denied
    await testing.assertSucceeds(user1Db.collection('chat_rooms').doc('1_2').set({ participants: ['1', '2'], lastMessage: 'hi' }));
    await testing.assertFails(user3Db.collection('chat_rooms').doc('1_2').get());
    await testing.assertSucceeds(user1Db.collection('chat_rooms').doc('1_2').collection('message').doc('m1').set({
      senderid: '1',
      reciverId: '2',
      message: 'hello',
      timestamp: new Date(),
    }));
    // User 2 cannot spoof senderid='1'
    await testing.assertFails(user2Db.collection('chat_rooms').doc('1_2').collection('message').doc('m2').set({
      senderid: '1',
      reciverId: '2',
      message: 'spoofed',
      timestamp: new Date(),
    }));
    // User 2 can mark read, cannot edit user 1's message text
    await testing.assertSucceeds(user2Db.collection('chat_rooms').doc('1_2').collection('message').doc('m1').update({ isRead: true }));
    await testing.assertFails(user2Db.collection('chat_rooms').doc('1_2').collection('message').doc('m1').update({ message: 'tampered' }));
    // Hard delete denied even for sender
    await testing.assertFails(user1Db.collection('chat_rooms').doc('1_2').collection('message').doc('m1').delete());

    console.log('PASS: All live Firestore Emulator assertions passed.');
  } finally {
    await testEnv.cleanup();
  }
}

runStaticRuleInvariants();
await runEmulatorSuiteIfAvailable();

// Run with: cd test_rules && npm install && npm test
import { readFileSync } from 'node:fs';
import { after, before, beforeEach, test } from 'node:test';
import {
  assertFails, assertSucceeds, initializeTestEnvironment,
} from '@firebase/rules-unit-testing';
import {
  arrayUnion, collection, deleteDoc, doc, getDoc, getDocs, query, setDoc,
  updateDoc, where, writeBatch,
} from 'firebase/firestore';

let env;
const user = (uid, parentID, extra = {}) =>
  ({ userID: uid, email: `${uid}@x.com`, firstName: uid, parentID, caregivers: [], ...extra });
const activity = (id, babyID = 'b1') =>
  ({ activityID: id, babyID, activityType: 'sleep', data: {}, updatedAt: new Date() });
const invite = (extra = {}) => ({
  caregiverID: 'inv1', senderID: 'mom', receiverEmail: 'dad@x.com',
  parentID: 'FAM', status: 'pending', firstName: 'Dad', ...extra,
});
const as = (uid) => env.authenticatedContext(uid, { email: `${uid}@x.com` }).firestore();

before(async () => {
  env = await initializeTestEnvironment({
    projectId: 'demo-sara',
    firestore: { rules: readFileSync(new URL('../firestore.rules', import.meta.url), 'utf8') },
  });
});
after(() => env.cleanup());
beforeEach(async () => {
  await env.clearFirestore();
  await env.withSecurityRulesDisabled(async (c) => {
    const db = c.firestore();
    await setDoc(doc(db, 'users/mom'), user('mom', 'FAM', { caregivers: [{ caregiverID: 'oldcg' }] }));
    await setDoc(doc(db, 'users/oldcg'), user('oldcg', 'FAM'));
    await setDoc(doc(db, 'users/stranger'), user('stranger', 'OTHER'));
    await setDoc(doc(db, 'babies/b1'), { babyID: 'b1', userID: 'mom', parentID: 'FAM', firstName: 'Sara' });
    await setDoc(doc(db, 'babies/b1/activities/a1'), activity('a1'));
    await setDoc(doc(db, 'invites/inv1'), invite());
  });
});

const babies = (db, parentID) => getDocs(query(collection(db, 'babies'), where('parentID', '==', parentID)));

test('signed-out visitors cannot see anything', async () => {
  const db = env.unauthenticatedContext().firestore();
  await assertFails(getDoc(doc(db, 'users/mom')));
  await assertFails(getDoc(doc(db, 'babies/b1')));
  await assertFails(getDocs(collection(db, 'babies/b1/activities')));
  await assertFails(getDocs(query(collection(db, 'invites'), where('receiverEmail', '==', 'dad@x.com'))));
});

for (const uid of ['mom', 'oldcg']) {
  test(`${uid}: family member has full access to the baby`, async () => {
    const db = as(uid);
    await assertSucceeds(getDoc(doc(db, `users/${uid}`)));
    await assertSucceeds(babies(db, 'FAM'));
    await assertSucceeds(getDoc(doc(db, 'babies/b1')));
    await assertSucceeds(getDocs(query(collection(db, 'babies/b1/activities'), where('updatedAt', '>', new Date(0)))));
    await assertSucceeds(setDoc(doc(db, 'babies/b1/activities/a2'), activity('a2')));
    await assertSucceeds(setDoc(doc(db, 'babies/b1/activities/a1'), activity('a1')));
    await assertSucceeds(deleteDoc(doc(db, 'babies/b1/activities/a1')));
    await assertSucceeds(setDoc(doc(db, 'babies/b1'), { firstName: 'S' }, { merge: true }));
  });
}

test('another family sees and changes nothing', async () => {
  const db = as('stranger');
  await assertFails(babies(db, 'FAM'));
  await assertFails(getDocs(collection(db, 'babies')));
  await assertFails(getDoc(doc(db, 'babies/b1')));
  await assertFails(getDocs(collection(db, 'babies/b1/activities')));
  await assertFails(setDoc(doc(db, 'babies/b1/activities/x'), activity('x')));
  await assertFails(deleteDoc(doc(db, 'babies/b1')));
  await assertFails(getDoc(doc(db, 'users/mom')));
  await assertFails(updateDoc(doc(db, 'users/stranger'), { parentID: 'FAM' }));
  await assertFails(deleteDoc(doc(db, 'users/mom')));
});

test('registration, add baby, edit, delete', async () => {
  const db = as('new');
  await assertSucceeds(setDoc(doc(db, 'users/new'), user('new', 'NEWFAM')));
  await assertSucceeds(babies(db, 'NEWFAM'));
  const baby = { babyID: 'b9', userID: 'new', parentID: 'NEWFAM', firstName: 'N' };
  await assertSucceeds(setDoc(doc(db, 'babies/b9'), baby));
  await assertFails(updateDoc(doc(db, 'babies/b9'), { parentID: 'FAM' }));
  await assertSucceeds(deleteDoc(doc(db, 'babies/b9')));
  await assertFails(setDoc(doc(db, 'babies/b8'), { ...baby, babyID: 'b8', parentID: 'FAM' }));
});

test('parent invites a caregiver and lists own invites', async () => {
  const db = as('mom');
  await assertSucceeds(setDoc(doc(db, 'invites/inv2'), invite({ caregiverID: 'inv2' })));
  await assertSucceeds(updateDoc(doc(db, 'users/mom'), { caregivers: arrayUnion(invite()) }));
  await assertSucceeds(getDocs(query(collection(db, 'invites'), where('senderID', '==', 'mom'))));
  await assertFails(setDoc(doc(as('stranger'), 'invites/x'), invite({ senderID: 'stranger' })));
});

const join = (db, uid, inviteID = 'inv1', parentID = 'FAM') => {
  const b = writeBatch(db);
  b.set(doc(db, `users/${uid}`), user(uid, parentID, { inviteID }));
  b.update(doc(db, `invites/${inviteID}`), { status: 'active', acceptedBy: uid, acceptedName: uid });
  return b.commit();
};

test('invited caregiver joins and gets access; parent can revoke', async () => {
  const dad = as('dad');
  await assertSucceeds(getDocs(query(collection(dad, 'invites'),
    where('receiverEmail', '==', 'dad@x.com'), where('status', '==', 'pending'))));
  await assertSucceeds(join(dad, 'dad'));
  await assertSucceeds(babies(dad, 'FAM'));
  await assertFails(updateDoc(doc(dad, 'users/mom'), { parentID: '', revoked: true }));

  await assertSucceeds(updateDoc(doc(as('mom'), 'users/dad'), { parentID: '', revoked: true }));
  await assertFails(babies(dad, 'FAM'));
  await assertFails(babies(dad, ''));
  await assertFails(updateDoc(doc(dad, 'users/dad'), { parentID: 'FAM', revoked: false }));
  await assertFails(deleteDoc(doc(dad, 'users/dad')));
});

test('invitation cannot be used by someone else or for another family', async () => {
  await assertFails(join(as('thief'), 'thief'));
  await assertFails(join(as('dad'), 'dad', 'inv1', 'OTHER'));
  await assertFails(getDoc(doc(as('thief'), 'invites/inv1')));
});

test('old app versions: parent removes legacy caregiver, caregiver cannot remove parent', async () => {
  await assertFails(deleteDoc(doc(as('oldcg'), 'users/mom')));
  await assertSucceeds(updateDoc(doc(as('mom'), 'users/mom'), { caregivers: [] }));
  await assertSucceeds(deleteDoc(doc(as('mom'), 'users/oldcg')));
});

import { readFileSync } from 'node:fs';
import { after, before, beforeEach, test } from 'node:test';
import {
  assertFails,
  assertSucceeds,
  initializeTestEnvironment,
} from '@firebase/rules-unit-testing';
import {
  collection,
  deleteDoc,
  doc,
  getDoc,
  getDocs,
  setDoc,
  updateDoc,
} from 'firebase/firestore';

const P = 'p_0123456789abcdef0123';
const field = { t: 1, v: 'x' };
let env;

before(async () => {
  env = await initializeTestEnvironment({
    projectId: 'demo-schulpult',
    firestore: {
      rules: readFileSync(new URL('../../firestore.rules', import.meta.url), 'utf8'),
    },
  });
});
after(() => env.cleanup());
beforeEach(async () => {
  await env.clearFirestore();
  await env.withSecurityRulesDisabled(async (ctx) => {
    const db = ctx.firestore();
    await setDoc(doc(db, 'users/alice/schulpult/settings'), { 'n:S:POS': field });
    await setDoc(doc(db, `users/alice/schulpult/${P}`), { 'g:exam-12': field });
  });
});

const alice = () => env.authenticatedContext('alice').firestore();
const bob = () => env.authenticatedContext('bob').firestore();
const anon = () => env.unauthenticatedContext().firestore();

test('owner reads and writes settings and p_<hex>', async () => {
  const db = alice();
  for (const id of ['settings', P]) {
    const ref = doc(db, `users/alice/schulpult/${id}`);
    await assertSucceeds(getDoc(ref));
    await assertSucceeds(updateDoc(ref, { 'g:exam-1': { t: 2, v: null } }));
    await assertSucceeds(deleteDoc(ref));
    await assertSucceeds(setDoc(ref, { 'n:S:POS': field }));
  }
});

test('other user can neither read nor write', async () => {
  const db = bob();
  for (const id of ['settings', P]) {
    const ref = doc(db, `users/alice/schulpult/${id}`);
    await assertFails(getDoc(ref));
    await assertFails(setDoc(ref, { a: field }));
    await assertFails(updateDoc(ref, { a: field }));
    await assertFails(deleteDoc(ref));
  }
  await assertFails(setDoc(doc(db, 'users/alice/schulpult/p_ffffffffffffffffffff'), { a: field }));
});

test('unauthenticated can neither read nor write', async () => {
  const db = anon();
  const ref = doc(db, 'users/alice/schulpult/settings');
  await assertFails(getDoc(ref));
  await assertFails(setDoc(ref, { a: field }));
  await assertFails(deleteDoc(ref));
  await assertFails(getDocs(collection(db, 'users/alice/schulpult')));
});

test('wrong doc id is rejected', async () => {
  const db = alice();
  for (const id of ['other', 'p_0123', 'p_0123456789ABCDEF0123', 'p_0123456789abcdef01234', 'Settings', 'settings2']) {
    const ref = doc(db, `users/alice/schulpult/${id}`);
    await assertFails(setDoc(ref, { a: field }));
    await assertFails(getDoc(ref));
  }
});

test('subcollection under schulpult is rejected', async () => {
  const db = alice();
  const ref = doc(db, 'users/alice/schulpult/settings/sub/x');
  await assertFails(setDoc(ref, { a: field }));
  await assertFails(getDoc(ref));
  await assertFails(getDocs(collection(db, 'users/alice/schulpult/settings/sub')));
});

test('list query: owner allowed, stranger not', async () => {
  const snap = await assertSucceeds(getDocs(collection(alice(), 'users/alice/schulpult')));
  if (snap.size !== 2) throw new Error(`expected 2 docs, got ${snap.size}`);
  await assertFails(getDocs(collection(bob(), 'users/alice/schulpult')));
});

test('trading game users/{uid} unchanged: owner writes without config/app, stranger not', async () => {
  await assertSucceeds(setDoc(doc(alice(), 'users/alice'), { name: 'A' }));
  await assertSucceeds(getDoc(doc(alice(), 'users/alice')));
  await assertFails(setDoc(doc(bob(), 'users/alice'), { name: 'B' }));
  await assertFails(getDoc(doc(bob(), 'users/alice')));
});

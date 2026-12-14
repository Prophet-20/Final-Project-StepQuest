// Live test using disposable identities. No credentials are printed or saved.
// Run after deploying storage.rules. Cleans up its users and uploaded object.
import {readFileSync} from 'node:fs';
import {randomBytes} from 'node:crypto';
import {createRequire} from 'node:module';
const require = createRequire(import.meta.url);
const {api: admin} = require(process.env.STEPQUEST_ADMIN_HELPER);
const options = readFileSync(new URL('../lib/firebase_options.dart', import.meta.url), 'utf8');
const key = options.match(/apiKey: '([^']+)'/)[1];
const bucket = options.match(/storageBucket: '([^']+)'/)[1];
const users = [];
let object;
async function auth(action, data) {
  const response = await fetch(`https://identitytoolkit.googleapis.com/v1/accounts:${action}?key=${key}`, {method:'POST', headers:{'Content-Type':'application/json'},body:JSON.stringify(data)});
  const result = await response.json();
  if (!response.ok) throw Error(`Auth ${action} failed (${response.status}: ${result.error?.message})`);
  return result;
}
function check(value, label) {if (!value) throw Error(label); console.log(`PASS ${label}`);}
try {
  const guest = await auth('signUp', {returnSecureToken:true});users.push(guest);
  const email = `stepquest-qa-${randomBytes(8).toString('hex')}@example.com`;
  const password = randomBytes(24).toString('base64url');
  const linked = await auth('signUp', {idToken:guest.idToken,email,password,returnSecureToken:true});
  users[0]=linked;
  check(linked.localId===guest.localId,'Guest upgrade preserves UID');
  const signed = await auth('signInWithPassword', {email,password,returnSecureToken:true});users[0]=signed;
  check(signed.localId===guest.localId,'Email sign-in restores same player');
  const other = await auth('signUp',{returnSecureToken:true});users.push(other);
  object=`users/${signed.localId}/avatar`;
  const root=`https://firebasestorage.googleapis.com/v0/b/${bucket}/o`;
  const png=Buffer.from('iVBORw0KGgoAAAANSUhEUgAAAAEAAAABCAQAAAC1HAwCAAAAC0lEQVR42mP8/x8AAwMCAO+aRFkAAAAASUVORK5CYII=','base64');
  const upload = (token, type, data) => fetch(`${root}?uploadType=media&name=${encodeURIComponent(object)}`, {method:'POST',headers:{Authorization:`Bearer ${token}`,'Content-Type':type},body:data});
  check((await upload(signed.idToken,'image/png',png)).ok,'Owner photo upload');
  const download=await fetch(`${root}/${encodeURIComponent(object)}?alt=media`,{headers:{Authorization:`Bearer ${signed.idToken}`}});
  check(download.ok && Buffer.from(await download.arrayBuffer()).equals(png),'Owner photo download matches');
  const denied=await fetch(`${root}/${encodeURIComponent(object)}?alt=media`,{headers:{Authorization:`Bearer ${other.idToken}`}});
  check(denied.status===403,'Another player cannot read photo');
  check((await upload(other.idToken,'image/png',png)).status===403,'Another player cannot overwrite photo');
  check((await upload(signed.idToken,'text/plain','invalid')).status===403,'Non-image upload rejected');
  check((await upload(signed.idToken,'image/png',Buffer.alloc(2*1024*1024+1))).status===403,'Oversized upload rejected');
} finally {
  if(object) await admin(`https://storage.googleapis.com/storage/v1/b/${bucket}/o/${encodeURIComponent(object)}`,'DELETE');
  for(const user of users) await auth('delete',{idToken:user.idToken});
  console.log('Temporary test identities and photo removed.');
}

const {test} = require('node:test');
const {readFileSync} = require('node:fs');
const {initializeTestEnvironment,assertFails,assertSucceeds} = require('@firebase/rules-unit-testing');
const {ref,uploadBytes,getBytes,deleteObject} = require('firebase/storage');

test('private portraits enforce owner, MIME type, path and 2 MiB maximum', async () => {
  const env = await initializeTestEnvironment({projectId:'demo-stepquest',storage:{
    host:'127.0.0.1',port:9199,rules:readFileSync('../storage.rules','utf8')
  }});
  try {
    const key='users/alice/avatar';
    const owner=env.authenticatedContext('alice').storage();
    const a=ref(owner,key), b=ref(env.authenticatedContext('bob').storage(),key);
    const put=(file,size,type='image/png')=>uploadBytes(file,new Uint8Array(size),{contentType:type});
    await assertSucceeds(put(a,2097152));
    await assertSucceeds(getBytes(a));
    await assertFails(getBytes(b));
    await assertFails(getBytes(ref(env.unauthenticatedContext().storage(),key)));
    await assertFails(put(b,10));
    await assertFails(put(a,1,'text/plain'));
    await assertFails(put(a,0));
    await assertFails(put(a,2097153));
    await assertFails(put(ref(owner,'users/alice/other'),10));
    await assertFails(deleteObject(b));
    await assertFails(deleteObject(a));
  } finally { await env.cleanup(); }
});

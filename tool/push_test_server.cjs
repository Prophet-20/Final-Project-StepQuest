// Local one-shot bridge for integration_test/services_test.dart. Never logs tokens.
const http=require('node:http');
const {api}=require(process.env.STEPQUEST_ADMIN_HELPER);
const nonce=process.env.STEPQUEST_TEST_NONCE;
if(!nonce)throw Error('STEPQUEST_TEST_NONCE required');
let used=false;
const server=http.createServer(async(req,res)=>{
 if(req.method!=='POST'||req.url!=='/push'||req.headers['x-test-nonce']!==nonce||used){res.writeHead(403);return res.end();}
 let data='';for await(const chunk of req){data+=chunk;if(data.length>8192){res.writeHead(413);return res.end();}}
 try{
  const {token}=JSON.parse(data);if(typeof token!=='string'||token.length>4096)throw Error('Invalid token');used=true;
  await api('https://fcm.googleapis.com/v1/projects/stepquest-gsu-bc26/messages:send','POST',{message:{token,notification:{title:'StepQuest QA notification',body:'Disposable emulator delivery check'},data:{target:'quest'}}});
  res.writeHead(200);res.end('sent');console.log('FCM accepted the targeted emulator test message.');
 }catch(error){res.writeHead(500);res.end('failed');console.error('FCM test request failed:',error.message);}
});
server.listen(8765,'127.0.0.1',()=>console.log('Local test bridge ready.'));
setTimeout(()=>server.close(),180000);

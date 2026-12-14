const http=require('node:http');
const {api}=require(process.env.STEPQUEST_ADMIN_HELPER);
const nonce=process.env.STEPQUEST_TEST_NONCE;
if(!nonce)throw Error('STEPQUEST_TEST_NONCE required');
const url='https://firebaseremoteconfig.googleapis.com/v1/projects/stepquest-gsu-bc26/remoteConfig';
let original;
async function update(value){
 const {data,etag}=await api(url,'GET',undefined,{withHeaders:true});
 original ??= data.parameters.show_adventure_banner;
 delete data.version;
 data.parameters.show_adventure_banner=value===null?original:{...data.parameters.show_adventure_banner,defaultValue:{value:String(value)}};
 await api(url,'PUT',data,{headers:{'If-Match':etag}});
}
const server=http.createServer(async(req,res)=>{
 if(req.method!=='POST'||req.headers['x-test-nonce']!==nonce||!['/off','/on'].includes(req.url)){res.writeHead(403);return res.end();}
 try{await update(req.url==='/on');res.end('published');console.log('Published test banner state:',req.url.slice(1));}catch(e){res.writeHead(500);res.end('failed');console.error(e.message);}
});
let closing=false;
async function close(){if(closing)return;closing=true;try{if(original)await update(null);console.log('Original banner flag restored.');}finally{server.close();process.exit();}}
process.on('SIGTERM',close);process.on('SIGINT',close);
server.listen(8766,'127.0.0.1',()=>console.log('Local Remote Config test bridge ready.'));
setTimeout(close,180000);

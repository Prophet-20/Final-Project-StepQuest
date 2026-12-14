const {createHash}=require('node:crypto');
const {once}=require('./transactions');
const allowedActions=['createGuild','joinGuild','leaveGuild','rotateInvite'];
const validName=value=>typeof value==='string'&&[...value.trim()].length>=2&&[...value.trim()].length<=20;

function applyGuild(db,request){
 return once(db,request,'guild',async(tx,user)=>{
  const input=request.data();
  const reject=message=>({status:'rejected',message});
  if(!allowedActions.includes(input.action))return reject('Unknown guild action.');
  const permitted=input.action==='createGuild'?['action','name']:input.action==='joinGuild'?['action','code']:['action'];
  if(Object.keys(input).some(k=>!permitted.includes(k)))return reject('Unsupported guild field.');
  const profile=await tx.get(user);
  const current=profile.get('guildId');
  const name=profile.get('displayName');
  if(!name)return reject('Save your character first.');
  // Deterministic across retries; invitation collisions reject without overwriting.
  const code=createHash('sha256').update(user.id+':'+request.id).digest('hex').slice(0,12).toUpperCase();
  if(input.action==='createGuild'){
   if(current)return reject('Leave your current guild first.');
   if(!validName(input.name))return reject('Use a guild name with 2–20 characters.');
   const invite=db.collection('guildInvites').doc(code);
   if((await tx.get(invite)).exists)return reject('Invitation collision; try again.');
   const guild=db.collection('guilds').doc(user.id+'_'+request.id);
   tx.create(guild,{name:input.name.trim(),ownerId:user.id,inviteCode:code,memberCount:1});
   tx.create(guild.collection('members').doc(user.id),{displayName:name});
   tx.create(invite,{guildId:guild.id});tx.set(user,{guildId:guild.id},{merge:true});
   return {status:'created',message:'Guild created.',guildId:guild.id};
  }
  if(input.action==='joinGuild'){
   if(current)return reject('Leave your current guild first.');
   if(typeof input.code!=='string'||!/^([A-F0-9]{12})$/.test(input.code))return reject('Enter the 12-character invitation code.');
   const invitation=await tx.get(db.collection('guildInvites').doc(input.code));
   if(!invitation.exists)return reject('Invitation not found.');
   const guild=db.collection('guilds').doc(invitation.get('guildId'));
   const data=await tx.get(guild);
   if(!data.exists||!data.get('ownerId'))return reject('This guild is closed.');
   const count=data.get('memberCount')??0;
   if(count>=20)return reject('This guild has reached its 20-member limit.');
   tx.set(guild.collection('members').doc(user.id),{displayName:name});
   tx.update(guild,{memberCount:count+1});tx.set(user,{guildId:guild.id},{merge:true});
   return {status:'joined',message:'Joined the guild.',guildId:guild.id};
  }
  if(!current)return reject('Join a guild first.');
  const guild=db.collection('guilds').doc(current);const data=await tx.get(guild);
  const member=await tx.get(guild.collection('members').doc(user.id));
  if(!data.exists||!member.exists)return reject('Guild membership is unavailable.');
  if(input.action==='rotateInvite'){
   if(data.get('ownerId')!==user.id)return reject('Only the guild owner can replace invitations.');
   const invite=db.collection('guildInvites').doc(code);
   if((await tx.get(invite)).exists)return reject('Invitation collision; try again.');
   tx.delete(db.collection('guildInvites').doc(data.get('inviteCode')));
   tx.create(invite,{guildId:current});tx.update(guild,{inviteCode:code});
   return {status:'rotated',message:'Invitation replaced. The previous code no longer works.'};
  }
  const all=await tx.get(guild.collection('members'));
  const remaining=all.docs.map(d=>d.id).filter(id=>id!==user.id).sort();
  const ownerId=data.get('ownerId')===user.id?remaining[0]??null:data.get('ownerId');
  tx.delete(member.ref);tx.update(guild,{memberCount:remaining.length,ownerId});
  tx.set(user,{guildId:null},{merge:true});
  if(!remaining.length)tx.delete(db.collection('guildInvites').doc(data.get('inviteCode')));
  return {status:'left',message:'Left the guild. Your completed daily quest cannot award another point.'};
 });
}
module.exports={applyGuild};

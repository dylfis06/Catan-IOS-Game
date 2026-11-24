import assert from 'node:assert/strict';
import {execFileSync} from 'node:child_process';
const origin=process.env.BASE_URL||'http://localhost:8088';
let cookie;
async function call(path,body){const res=await fetch(origin+'/api/'+path,{method:body?'POST':'GET',headers:{Origin:origin,'Content-Type':'application/json',...(cookie?{Cookie:cookie}:{})},body:body?JSON.stringify(body):undefined});assert.ok(res.ok,await res.clone().text());if(res.headers.get('set-cookie'))cookie=res.headers.get('set-cookie').split(';')[0];return res.json();}
let room=await call('lobbies',{name:'Restart test',count:3});
async function setup(operation,fields={}){room=await call(`rooms/${room.room}/commands`,{version:1,room:room.room,id:crypto.randomUUID(),sequence:room.sequence,operation,...fields});}
await setup('bot',{seat:1,difficulty:'easy'});
await setup('bot',{seat:2,difficulty:'medium'});
await setup('ready',{ready:true});
await setup('start');
const placement=room.game.legal.find(action=>action.type==='settlement');
assert.ok(placement,'Host must be able to place the first settlement');
const command={version:1,room:room.room,id:crypto.randomUUID(),sequence:room.sequence,operation:'action',action:placement};
const committed=await call(`rooms/${room.room}/commands`,command);
execFileSync('docker',['compose','--project-directory','Deploy','restart','server'],{stdio:'inherit'});
let restored;for(let i=0;i<60;i++){try{restored=await call(`rooms/${room.room}`);break;}catch{await new Promise(r=>setTimeout(r,1000));}}
assert.equal(restored?.sequence,committed.sequence);assert.deepEqual(restored?.game,committed.game);
const replay=await call(`rooms/${room.room}/commands`,command);assert.equal(replay.sequence,committed.sequence);
assert.deepEqual(replay.game,committed.game);
console.log('Active game, placement and action receipt survived an actual server restart.');

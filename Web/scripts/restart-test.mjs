import assert from 'node:assert/strict';
import {execFileSync} from 'node:child_process';
const origin=process.env.BASE_URL||'http://localhost:8088';
let cookie;
async function call(path,body){const res=await fetch(origin+'/api/'+path,{method:body?'POST':'GET',headers:{Origin:origin,'Content-Type':'application/json',...(cookie?{Cookie:cookie}:{})},body:body?JSON.stringify(body):undefined});assert.ok(res.ok,await res.clone().text());if(res.headers.get('set-cookie'))cookie=res.headers.get('set-cookie').split(';')[0];return res.json();}
let room=await call('lobbies',{name:'Restart test',count:3});
const seats=[cookie];
for(let p=1;p<3;p++){await call(`lobbies/${room.room}/join`,{name:`Restart friend ${p}`});seats.push(cookie);}
async function setup(player,operation,fields={}){cookie=seats[player];room=await call(`rooms/${room.room}`);room=await call(`rooms/${room.room}/commands`,{version:1,room:room.room,id:crypto.randomUUID(),sequence:room.sequence,operation,...fields});}
for(let p=0;p<3;p++)await setup(p,'ready',{ready:true});
await setup(0,'start');
cookie=seats[room.game.decisionPlayer];room=await call(`rooms/${room.room}`);
const placement=room.game.legal.find(action=>action.type==='settlement');
assert.ok(placement,'The randomly selected starting player must have a legal settlement');
const command={version:1,room:room.room,id:crypto.randomUUID(),sequence:room.sequence,operation:'action',action:placement};
const committed=await call(`rooms/${room.room}/commands`,command);
execFileSync('docker',['compose','--project-directory','Deploy','restart','server'],{stdio:'inherit'});
let restored;for(let i=0;i<60;i++){try{restored=await call(`rooms/${room.room}`);break;}catch{await new Promise(r=>setTimeout(r,1000));}}
assert.equal(restored?.sequence,committed.sequence);assert.deepEqual(restored?.game,committed.game);
const replay=await call(`rooms/${room.room}/commands`,command);assert.equal(replay.sequence,committed.sequence);
assert.deepEqual(replay.game,committed.game);
console.log('Active game, placement and action receipt survived an actual server restart.');

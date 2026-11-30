import type {Command,Snapshot} from './protocol';
/** crypto.randomUUID exists only in secure contexts (HTTPS/localhost); plain-http LAN addresses fall back to getRandomValues. */
export function newId():string {
  if(typeof crypto.randomUUID==='function')return crypto.randomUUID();
  const b=crypto.getRandomValues(new Uint8Array(16));b[6]=(b[6]&0x0f)|0x40;b[8]=(b[8]&0x3f)|0x80;
  const h=[...b].map(x=>x.toString(16).padStart(2,'0')).join('');
  return `${h.slice(0,8)}-${h.slice(8,12)}-${h.slice(12,16)}-${h.slice(16,20)}-${h.slice(20)}`;
}
export async function api(path:string, body?:unknown):Promise<Snapshot> {
  const res=await fetch('/api/'+path,{method:body===undefined?'GET':'POST',credentials:'same-origin',headers:{'Content-Type':'application/json'},body:body===undefined?undefined:JSON.stringify(body)});
  const data=await res.json(); if(!res.ok) throw new Error(data.message||data.reason||'Connection unavailable'); return data;
}
/** One socket per tab. A dropped acknowledgement retries the same UUID, never a new command. */
export class Connection {
  socket?:WebSocket; timer?:ReturnType<typeof setTimeout>; stopped=false; retries=0; pending?:Command; snapshot?:Snapshot;
  constructor(public room:string,public onState:(s:Snapshot)=>void,public onStatus:(s:string)=>void,public onError:(s:string)=>void) {this.connect();}
  connect(){if(this.stopped)return;this.onStatus('Connecting');const url=new URL('/ws',location.href);url.protocol=location.protocol==='https:'?'wss:':'ws:';url.searchParams.set('room',this.room);const ws=this.socket=new WebSocket(url);
    ws.onopen=()=>{this.retries=0;this.onStatus('Connected');if(this.pending)ws.send(JSON.stringify(this.pending));};
    ws.onmessage=e=>{if(this.stopped)return;try{const msg=JSON.parse(e.data);if(msg.type==='snapshot'&&msg.version===1){if(!this.snapshot||msg.sequence>=this.snapshot.sequence){this.snapshot=msg;this.onState(msg);}}else if(msg.type==='ack'){if(msg.id===this.pending?.id)this.pending=undefined;if(this.snapshot)this.onState({...this.snapshot});}else if(msg.type==='error'){this.pending=undefined;this.onError(msg.message);if(msg.code==='stale'||msg.code==='conflict')this.sync();}}catch{this.onError('Invalid server message. Reconnect.');}};
    ws.onclose=()=>{if(this.stopped)return;this.onStatus(navigator.onLine?'Disconnected — reconnecting':'Offline — server required');this.timer=setTimeout(()=>this.connect(),Math.min(15000,500*2**this.retries++)+Math.random()*300);};ws.onerror=()=>ws.close();
  }
  sync(){if(this.socket?.readyState===WebSocket.OPEN)this.socket.send(JSON.stringify({version:1,room:this.room,id:newId(),sequence:this.snapshot?.sequence??0,operation:'sync'}));}
  send(operation:string,fields:Partial<Command>={}) {if(this.pending)throw new Error('Waiting for the previous action.');if(!this.snapshot||this.socket?.readyState!==WebSocket.OPEN)throw new Error('Reconnect before acting.');this.pending={...fields,version:1,room:this.room,id:newId(),sequence:this.snapshot.sequence,operation};this.socket.send(JSON.stringify(this.pending));}
  close(){this.stopped=true;clearTimeout(this.timer);this.socket?.close();}
}

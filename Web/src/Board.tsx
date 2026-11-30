import {useEffect,useRef} from 'react';
import {Application,Assets,Container,Graphics,Sprite,Text,Point} from 'pixi.js';
// Pixi's interpreter fallback supports our CSP without permitting JavaScript eval.
import 'pixi.js/unsafe-eval';
import {assets,colors,playback,sameAction,type Action,type Snapshot} from './protocol';

/** insets: screen pixels covered by the HUD overlays at the top, bottom and right of the board. */
type Props={snapshot:Snapshot;kind:string;selected?:Action;select:(a:Action)=>void;speed:number;reset:number;insets?:()=>{top:number;bottom:number;right?:number}};
export function Board(props:Props){
  const mount=useRef<HTMLDivElement>(null),current=useRef(props),paint=useRef<()=>void>(()=>{});current.current=props;
  useEffect(()=>{paint.current();},[props]);
  useEffect(()=>{
    const app=new Application();let dead=false,ready=false;const host=mount.current!;
    const world=new Container(),base=new Container(),pieces=new Container(),overlay=new Container();
    world.addChild(base,pieces,overlay);let staticKey='',revision=-1,overlayKey='',reset=-1,diceID='',producedAt=0,buildAt=0;
    let glows:Graphics[]=[],pulses:{node:Graphics;chosen:boolean}[]=[];
    // moved: the player panned or zoomed, so only Reset camera or a new board may re-fit the view.
    let moved=false,size={w:0,h:0};
    const reduced=matchMedia('(prefers-reduced-motion: reduce)').matches;
    const unit=53,point=(i:number)=>{const v=current.current.snapshot.game!.board.vertices[i];return {x:v.x*Math.sqrt(3)/2*unit,y:-v.y/2*unit};};
    const center=(i:number)=>{const c=current.current.snapshot.game!.board.hexes[i].coordinate;return {x:(2*c.q+c.r)*Math.sqrt(3)/2*unit,y:-3*c.r/2*unit};};
    const text=(value:string,x:number,y:number,size=16,color='#102d38',parent:Container=base)=>{const t=new Text({text:value,style:{fontFamily:'Georgia',fontSize:size,fontWeight:'bold',fill:color}});t.anchor.set(.5);t.position.set(x,y);parent.addChild(t);return t;};
    // Fit the hexes and port labels into the area between the HUD overlays, centered on the middle of the hex grid
    // (which the coast circle shares) so the island sits symmetrically on screen whatever the port layout.
    const bounds=()=>{const g=current.current.snapshot.game!;let x0=Infinity,y0=Infinity,x1=-Infinity,y1=-Infinity;const add=(x:number,y:number,rx:number,ry:number)=>{x0=Math.min(x0,x-rx);x1=Math.max(x1,x+rx);y0=Math.min(y0,y-ry);y1=Math.max(y1,y+ry);};
      g.board.vertices.forEach((_,i)=>{const p=point(i);add(p.x,p.y,0,0);});
      g.board.ports.forEach(port=>{const e=g.board.edges[port.edge],a=point(e.a),b=point(e.b),x=(a.x+b.x)/2,y=(a.y+b.y)/2,len=Math.hypot(x,y);add(x+x/len*37,y+y/len*37,27,14);});
      const hx=Math.max(-x0,x1),hy=Math.max(-y0,y1);return {x:0,y:0,w:2*hx,h:2*hy};};
    // The background glow follows the island as it is fitted, panned and zoomed.
    const glowAt=()=>{host.style.setProperty('--map-x',world.x+'px');host.style.setProperty('--map-y',world.y+'px');host.style.setProperty('--map-r',Math.round(430*world.scale.x)+'px');};
    const fit=()=>{if(!current.current.snapshot.game)return;const inset=current.current.insets?.()??{top:0,bottom:0},pad=10,b=bounds(),right=Math.min(inset.right??0,app.screen.width*.6),width=Math.max(80,app.screen.width-right-2*pad),top=Math.min(inset.top,app.screen.height*.4),height=Math.max(80,app.screen.height-top-Math.min(inset.bottom,app.screen.height*.45)-2*pad);
      const scale=Math.min(width/b.w,height/b.h,2.2);world.scale.set(scale);world.position.set((app.screen.width-right)/2-b.x*scale,top+pad+height/2-b.y*scale);moved=false;size={w:app.screen.width,h:app.screen.height};glowAt();};
    // A real viewport change (rotation, window resize) re-fits an untouched view, and otherwise keeps the same spot centered.
    const resized=()=>{const w=app.screen.width,h=app.screen.height;if(w===size.w&&h===size.h)return;if(!moved){fit();return;}world.x+=(w-size.w)/2;world.y+=(h-size.h)/2;size={w,h};glowAt();};
    const draw=()=>{
      if(!ready||dead)return;const {snapshot:s,kind,selected}=current.current,g=s.game;if(!g)return;
      if(reset!==current.current.reset){reset=current.current.reset;fit();}
      const boardKey=JSON.stringify(g.board);
      if(staticKey!==boardKey){const first=!staticKey;staticKey=boardKey;base.removeChildren().forEach(n=>n.destroy());revision=-1;if(first||!moved)fit();
        const coast=new Graphics().ellipse(0,0,310,283).fill({color:0x35616a,alpha:.25});base.addChild(coast);
        g.board.hexes.forEach((tile,i)=>{const c=center(i),coords=tile.vertices.flatMap(v=>{const p=point(v);return[p.x,p.y];});base.addChild(new Graphics().poly(coords).fill(0xc6ae76).stroke({width:2,color:0x26454c}));
          const terrain=Sprite.from('/art/terrain-'+(tile.resource===undefined?'desert':assets[tile.resource])+'.svg');terrain.anchor.set(.5);terrain.position.set(c.x,c.y);terrain.width=Math.sqrt(3)*unit*.97;terrain.height=unit*1.94;base.addChild(terrain);
          if(tile.number){base.addChild(new Graphics().circle(c.x,c.y,16).fill(0xf6eed5).stroke({width:1.5,color:0x9f815a}));text(String(tile.number),c.x,c.y-2,17,[6,8].includes(tile.number)?'#a93e32':'#102d38');text('•'.repeat(6-Math.abs(7-tile.number)),c.x,c.y+10,7);}
        });
        g.board.ports.forEach(port=>{const e=g.board.edges[port.edge],a=point(e.a),b=point(e.b),x=(a.x+b.x)/2,y=(a.y+b.y)/2,len=Math.hypot(x,y),px=x+x/len*37,py=y+y/len*37;base.addChild(new Graphics().moveTo(a.x,a.y).lineTo(px,py).lineTo(b.x,b.y).stroke({color:0xc2b591,width:1.5}));base.addChild(new Graphics().roundRect(px-27,py-14,54,28,5).fill(0x173c48).stroke({width:1,color:0xd5b46e}));text(port.resource===undefined?'3:1':'2:1',px-(port.resource===undefined?0:10),py,11,'#f6eed5');if(port.resource!==undefined){const icon=Sprite.from('/art/resource-'+assets[port.resource]+'.svg');icon.anchor.set(.5);icon.position.set(px+14,py);icon.width=24;icon.height=24;base.addChild(icon);}});
      }
      if(revision!==g.revision){revision=g.revision;pieces.removeChildren().forEach(n=>n.destroy());glows=[];buildAt=performance.now();
        Object.entries(g.roads).forEach(([edge,owner])=>{const e=g.board.edges[+edge],a=point(e.a),b=point(e.b);pieces.addChild(new Graphics().moveTo(a.x,a.y).lineTo(b.x,b.y).stroke({width:10,color:0x102d38}).moveTo(a.x,a.y).lineTo(b.x,b.y).stroke({width:7,color:colors[s.seats[owner].color]}));});
        Object.entries(g.buildings).forEach(([v,b])=>{const p=point(+v),house=new Graphics().poly(b.city?[-12,9,-12,-10,-6,-16,1,-10,1,-4,12,-4,12,9]:[-9,8,-9,-4,0,-12,9,-4,9,8]).fill(colors[s.seats[b.owner].color]).stroke({width:2,color:0x102d38});house.position.set(p.x,p.y);pieces.addChild(house);text(String(b.owner+1),p.x,p.y,9,'#102d38',pieces);});
        const c=center(g.robber);pieces.addChild(new Graphics().ellipse(c.x+22,c.y-10,8,14).circle(c.x+22,c.y-27,6).fill(0x102d38).stroke({width:1.5,color:0xf6eed5}));
        const event=[...g.history].reverse().find(e=>e.kind==='dice');if(event?.id&&event.id!==diceID){diceID=event.id;producedAt=performance.now();}
        const roll=g.dice.reduce((a,b)=>a+b,0);g.board.hexes.forEach((h,i)=>{if(h.number===roll){const p=center(i),glow=new Graphics().circle(p.x,p.y,19).stroke({color:i===g.robber?0xe56b63:0x7cdd91,width:4});pieces.addChild(glow);glows.push(glow);}});
      }
      const key=JSON.stringify([s.sequence,kind,selected]);if(overlayKey!==key){overlayKey=key;overlay.removeChildren().forEach(n=>n.destroy());pulses=[];
        g.legal.filter(a=>a.type===kind).forEach(a=>{const chosen=!!selected&&sameAction(a,selected),node=new Graphics();if(a.type==='road'){const e=g.board.edges[a.index!],p=point(e.a),q=point(e.b);node.moveTo(p.x,p.y).lineTo(q.x,q.y).stroke({width:chosen?11:8,color:chosen?0xffffff:0xf2ce72});}else{const p=a.type==='moveRobber'?center(a.index!):point(a.index!);node.circle(p.x,p.y,a.type==='city'?16:13).fill({color:0xf2ce72,alpha:.25}).stroke({width:chosen?4:2,color:chosen?0xffffff:0xf2ce72});}overlay.addChild(node);pulses.push({node,chosen});});
      }
    };paint.current=draw;
    const pointers=new Map<number,{x:number;y:number}>();let start={x:0,y:0},drag=false,pinch=0;
    const local=(e:PointerEvent)=>{const r=app.canvas.getBoundingClientRect();return{x:e.clientX-r.left,y:e.clientY-r.top};};
    const down=(e:PointerEvent)=>{const p=local(e);pointers.set(e.pointerId,p);app.canvas.setPointerCapture(e.pointerId);if(pointers.size===1){start=p;drag=false;}else{drag=true;const pts=[...pointers.values()];pinch=Math.hypot(pts[0].x-pts[1].x,pts[0].y-pts[1].y);}};
    const move=(e:PointerEvent)=>{const old=pointers.get(e.pointerId);if(!old)return;const p=local(e);pointers.set(e.pointerId,p);if(pointers.size===2){const pts=[...pointers.values()],d=Math.hypot(pts[0].x-pts[1].x,pts[0].y-pts[1].y);world.scale.set(Math.max(.25,Math.min(3,world.scale.x*d/Math.max(1,pinch))));pinch=d;drag=true;moved=true;glowAt();}else if(Math.hypot(p.x-start.x,p.y-start.y)>6||drag){world.x+=p.x-old.x;world.y+=p.y-old.y;drag=true;moved=true;glowAt();}};
    const up=(e:PointerEvent)=>{const was=pointers.has(e.pointerId);pointers.delete(e.pointerId);if(!was||drag)return;const p=local(e),w=world.toLocal(new Point(p.x,p.y)),g=current.current.snapshot.game!;let best:Action|undefined,distance=24/world.scale.x;
      g.legal.filter(a=>a.type===current.current.kind).forEach(a=>{let d:number;if(a.type==='road'){const edge=g.board.edges[a.index!],u=point(edge.a),v=point(edge.b),dx=v.x-u.x,dy=v.y-u.y,t=Math.max(0,Math.min(1,((w.x-u.x)*dx+(w.y-u.y)*dy)/(dx*dx+dy*dy)));d=Math.hypot(w.x-u.x-t*dx,w.y-u.y-t*dy);}else{const c=a.type==='moveRobber'?center(a.index!):point(a.index!);d=Math.hypot(w.x-c.x,w.y-c.y);}if(d<distance){distance=d;best=a;}});if(best)current.current.select(best);
    };
    // Zoom around the cursor so the spot under it stays put.
    const wheel=(e:WheelEvent)=>{e.preventDefault();const r=app.canvas.getBoundingClientRect(),cx=e.clientX-r.left,cy=e.clientY-r.top,old=world.scale.x,next=Math.max(.25,Math.min(3,old*Math.exp(-e.deltaY*.001)));world.scale.set(next);world.x=cx-(cx-world.x)*next/old;world.y=cy-(cy-world.y)*next/old;moved=true;glowAt();};
    const resize=new ResizeObserver(()=>{if(ready&&!dead){app.resize();resized();}});
    (async()=>{await app.init({resizeTo:host,backgroundAlpha:0,antialias:true,resolution:Math.min(devicePixelRatio,2),autoDensity:true});if(dead){app.destroy(true);return;}await Assets.load([...assets.map(a=>'/art/resource-'+a+'.svg'),...[...assets,'desert'].map(a=>'/art/terrain-'+a+'.svg')]);if(dead){app.destroy(true);return;}host.appendChild(app.canvas);app.stage.addChild(world);ready=true;draw();resize.observe(host);
      app.canvas.addEventListener('pointerdown',down);app.canvas.addEventListener('pointermove',move);app.canvas.addEventListener('pointerup',up);app.canvas.addEventListener('pointercancel',e=>pointers.delete(e.pointerId));app.canvas.addEventListener('wheel',wheel,{passive:false});
      app.ticker.add(()=>{const now=performance.now(),speed=current.current.speed;for(const {node,chosen}of pulses)node.alpha=chosen?1:reduced?.85:.6+.25*Math.sin(now/1000*Math.PI*2);for(const glow of glows)glow.alpha=speed===3||now-producedAt>playback.glow[speed]?0:reduced?.9:.55+.45*Math.sin(now/180);pieces.alpha=speed===3||reduced?1:Math.min(1,.5+(now-buildAt)/playback.fade[speed]);});
    })().catch(()=>{host.setAttribute('data-error','Board rendering unavailable. Use Legal locations below.');});
    return()=>{dead=true;resize.disconnect();paint.current=()=>{};if(ready)app.destroy(true,{children:true});};
  },[]);
  return <div className="board" ref={mount} role="img" aria-label="Interactive island board" data-testid="game-board"/>;
}

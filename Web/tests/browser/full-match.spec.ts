import {test,expect} from '@playwright/test';
import type {Snapshot,Action} from '../../src/protocol';

test('a real network solo match reaches engine-declared victory',async({page,baseURL},testInfo)=>{
  test.skip(process.env.FULL_MATCH!=='1'||testInfo.project.name!=='desktop','Opt-in long-running real-backend match');
  test.setTimeout(20*60*1000);
  const origin=new URL(baseURL!).origin;
  const request=page.context().request;
  const created=await request.post(origin+'/api/lobbies',{headers:{Origin:origin},data:{name:'Network match',count:4}});
  expect(created.ok(),await created.text()).toBeTruthy();
  let view:Snapshot=await created.json();const code=view.room;
  const command=async(operation:string,fields:object={})=>{
    const response=await request.post(`${origin}/api/rooms/${code}/commands`,{headers:{Origin:origin},data:{version:1,room:code,id:crypto.randomUUID(),sequence:view.sequence,operation,...fields}});
    expect(response.ok(),await response.text()).toBeTruthy();view=await response.json();
  };
  for(let seat=1;seat<4;seat++)await command('bot',{seat,difficulty:'medium'});
  await command('ready',{ready:true});await command('start');
  await page.goto(origin);await page.evaluate(code=>localStorage.setItem('hf-room',code),code);
  await page.getByRole('button',{name:'Continue Game',exact:true}).click();
  await expect(page.locator('canvas')).toBeVisible({timeout:30000});
  for(let step=0;step<1000;step++){
    // Respect production command/read rate limits; never add a test-only action endpoint.
    await page.waitForTimeout(1200);
    const response=await request.get(`${origin}/api/rooms/${code}`);
    expect(response.ok(),await response.text()).toBeTruthy();view=await response.json();
    const game=view.game!;if(game.winner!==undefined)break;
    if(step%25===0)console.log('Network match progress',JSON.stringify({turn:game.turn,phase:game.phase,scores:game.players.map(p=>p.score)}));
    if(game.decisionPlayer!==view.viewer)continue;
    let action:Action|undefined;
    if(game.phase==='discard'){
      let remaining=game.discardCount;
      action={type:'discard',give:game.hand.map(n=>{const amount=Math.min(n,remaining);remaining-=amount;return amount;})};
    }else if(game.phase==='plenty')action={type:'plenty',take:[2,0,0,0,0]};
    else if(game.phase==='actions'){
      // This is a test player's policy over server-supplied legal moves, not a rules engine.
      for(const type of ['city','settlement','road','buyCard','endTurn']){action=game.legal.find(a=>a.type===type);if(action)break;}
    }else if(game.phase==='trade')action=game.legal.find(a=>a.type==='respond'&&a.accept===false)??game.legal.find(a=>a.type==='cancelTrade')??game.legal[0];
    else action=game.legal[0];
    expect(action,`No decision for phase ${game.phase}`).toBeDefined();
    await command('action',{action:{...action,tradeID:game.broadcast?.id??game.trade?.id}});
  }
  expect(view.game?.winner,'Match did not reach a legitimate victory within the test budget').toBeDefined();
  expect(view.game!.players[view.game!.winner!].score).toBeGreaterThanOrEqual(10);
  await expect(page.getByRole('dialog')).toContainText('wins');
  await page.screenshot({path:testInfo.outputPath('network-winner.png'),fullPage:true});
});

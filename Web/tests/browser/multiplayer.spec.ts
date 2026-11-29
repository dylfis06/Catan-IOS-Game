import {test,expect,request as isolatedRequest,type BrowserContext} from '@playwright/test';
import type {Snapshot,Command} from '../../src/protocol';
test.describe('real server and PostgreSQL',()=>{
  test.skip(!process.env.INTEGRATION,'Requires the actual Docker/Vapor/PostgreSQL backend');
  for(const [humans,count] of [[2,3],[3,3],[4,4],[1,4]]){
    test(`${humans} independent human browsers, ${count-humans} bots`,async({browser,baseURL},testInfo)=>{
      // Four independent software-rendered boards can be slow on Windows Docker hosts.
      // Individual assertions retain their normal short timeout.
      test.setTimeout(120000);
      const clients:BrowserContext[]=[];const origin=new URL(baseURL!).origin;
      try{
        const {viewport,isMobile,hasTouch,deviceScaleFactor,userAgent}=testInfo.project.use;
        for(let i=0;i<humans;i++)clients.push(await browser.newContext({viewport,isMobile,hasTouch,deviceScaleFactor,userAgent}));
        const create=await clients[0].request.post(`${origin}/api/lobbies`,{headers:{Origin:origin},data:{name:'Host',count}});
        expect(create.ok(),await create.text()).toBeTruthy();let state:Snapshot=await create.json();const code=state.room;
        for(let i=1;i<humans;i++){const res=await clients[i].request.post(`${origin}/api/lobbies/${code}/join`,{headers:{Origin:origin},data:{name:'Friend '+i}});expect(res.ok()).toBeTruthy();state=await res.json();}
        const command=async(p:number,operation:string,extra:Partial<Command>={})=>{const latest=await clients[p].request.get(`${origin}/api/rooms/${code}`);state=await latest.json();const res=await clients[p].request.post(`${origin}/api/rooms/${code}/commands`,{headers:{Origin:origin},data:{version:1,room:code,id:crypto.randomUUID(),sequence:state.sequence,operation,...extra}});expect(res.ok(),await res.text()).toBeTruthy();state=await res.json();};
        for(let i=humans;i<count;i++)await command(0,'bot',{seat:i,difficulty:'hard'});
        for(let i=0;i<humans;i++)await command(i,'ready',{ready:true});
        await command(0,'start');
        const pages=await Promise.all(clients.map(async client=>{const page=await client.newPage();await page.goto(origin);await page.evaluate(code=>localStorage.setItem('hf-room',code),code);await page.getByRole('button',{name:'Continue Game',exact:true}).click();await expect(page.locator('canvas')).toBeVisible({timeout:30000});return page;}));
        await pages[0].screenshot({path:testInfo.outputPath('live-board.png'),fullPage:true});
        await expect.poll(async()=>{state=await (await clients[0].request.get(`${origin}/api/rooms/${code}`)).json();return state.game!.decisionPlayer;},{timeout:30000}).toBeLessThan(humans);
        const p=state.game!.decisionPlayer, own:Snapshot=await (await clients[p].request.get(`${origin}/api/rooms/${code}`)).json();
        const body={version:1,room:code,id:crypto.randomUUID(),sequence:own.sequence,operation:'action',action:own.game!.legal[0]};
        const first=await clients[p].request.post(`${origin}/api/rooms/${code}/commands`,{headers:{Origin:origin},data:body});expect(first.ok()).toBeTruthy();
        const firstState:Snapshot=await first.json();
        for(const page of pages)await expect(page.locator('.announcement')).toContainText(firstState.game!.phaseLabel);
        const retry=await clients[p].request.post(`${origin}/api/rooms/${code}/commands`,{headers:{Origin:origin},data:body});expect(retry.ok()).toBeTruthy();expect((await retry.json()).game.buildings).toEqual(firstState.game!.buildings);
        const stale=await clients[p].request.post(`${origin}/api/rooms/${code}/commands`,{headers:{Origin:origin},data:{...body,id:crypto.randomUUID()}});expect(stale.ok()).toBeFalsy();
        const road=firstState.game!.legal.find(a=>a.type==='road')!;
        await pages[p].getByText('Legal locations',{exact:true}).click();
        await pages[p].getByRole('button',{name:`road ${road.index!+1}`,exact:true}).click();
        await pages[p].getByRole('button',{name:'Confirm',exact:true}).click();
        await expect.poll(async()=>{const current:Snapshot=await(await clients[p].request.get(`${origin}/api/rooms/${code}`)).json();return current.game!.roads[String(road.index)];}).toBe(p);
        await pages[p].reload();await pages[p].getByRole('button',{name:'Continue Game',exact:true}).click();await expect(pages[p].locator('canvas')).toBeVisible({timeout:30000});
        for(let i=0;i<humans;i++){const view=await (await clients[i].request.get(`${origin}/api/rooms/${code}`)).json();expect(view.game.random).toBeUndefined();expect(view.game.deck).toBeUndefined();for(const player of view.game.players){expect(player.resources).toBeUndefined();expect(player.cards).toBeUndefined();}}
        const outsider=await isolatedRequest.newContext();try{expect((await outsider.get(`${origin}/api/rooms/${code}`)).status()).toBe(401);}finally{await outsider.dispose();}
      }finally{await Promise.all(clients.map(c=>c.close()));}
    });
  }
});

import {describe,it,expect} from 'vitest';
import {equation,validExchange,sameAction} from '../src/protocol';
import {newId} from '../src/connection';
describe('non-authoritative presentation',()=>{
  it('projects gives and receives without mutating the hand',()=>{const hand=[3,2,1,4,0],before=[...hand];expect(equation(hand[0],1)).toBe('3 − 1 = 2');expect(equation(hand[4],2,true)).toBe('0 + 2 = 2');expect(equation(3,0)).toBe('3');expect(hand).toEqual(before);});
  it('bounds outgoing drafts and rejects empty, one-sided or overlapping trades',()=>{const h=[3,2,1,4,0];expect(validExchange(h,[1,0,0,0,0],[0,0,0,0,2])).toBe(true);for(const give of [[4,0,0,0,0],[-1,0,0,0,0],[0,0,0,0,0]])expect(validExchange(h,give,[0,0,0,0,1])).toBe(false);expect(validExchange(h,[1,0,0,0,0],[1,0,0,0,0])).toBe(false);});
  it('distinguishes accept and decline and placement IDs',()=>{expect(sameAction({type:'respond',accept:true},{type:'respond',accept:false})).toBe(false);expect(sameAction({type:'road',index:2},{type:'road',index:3})).toBe(false);});
});

it('newId uses crypto.randomUUID when available',()=>{expect(newId()).toMatch(/^[0-9a-f]{8}-[0-9a-f]{4}-4[0-9a-f]{3}-[89ab][0-9a-f]{3}-[0-9a-f]{12}$/);});
it('newId falls back to an RFC 4122 v4 UUID without randomUUID',()=>{
  const original=crypto.randomUUID;
  Object.defineProperty(crypto,'randomUUID',{value:undefined,configurable:true});
  try{expect(newId()).toMatch(/^[0-9a-f]{8}-[0-9a-f]{4}-4[0-9a-f]{3}-[89ab][0-9a-f]{3}-[0-9a-f]{12}$/);}
  finally{Object.defineProperty(crypto,'randomUUID',{value:original,configurable:true});}
});

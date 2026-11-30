export type Resource = number;
export const names = ['Wood','Brick','Wool','Wheat','Ore'];
export const assets = ['wood','brick','wool','wheat','ore'];
export const colors = ['#ed816b','#69b5d3','#e9c56b','#b59bdc'];
export type Difficulty = 'easy'|'medium'|'hard';
export interface Action {type:string;index?:number;resource?:number;otherResource?:number;card?:string;accept?:boolean;give?:number[];take?:number[];tradeID?:number}
export interface Offer {id:number;proposer:number;responder:number;give:{values:number[]};take:{values:number[]};counters:number}
export interface Broadcast {id:number;proposer:number;give:{values:number[]};take:{values:number[]};recipients:number[];responses:{player:number;reply:string;offer:Offer}[]}
export interface BoardData {vertices:{x:number;y:number;edges:number[];hexes:number[]}[];edges:{a:number;b:number;hexes:number[]}[];hexes:{coordinate:{q:number;r:number};resource?:number;number?:number;vertices:number[]}[];ports:{edge:number;resource?:number}[]}
export interface Event {id?:string;kind:string;player:number;message:string;location?:number}
export interface Game {board:BoardData;buildings:Record<string,{owner:number;city:boolean}>;roads:Record<string,number>;players:{name:string;score:number;resourceCount:number;cardCount:number;knights:number}[];hand:number[];cards:{kind:string;name:string;description:string;playable:boolean;boughtThisTurn:boolean}[];legal:Action[];phase:string;phaseLabel:string;active:number;decisionPlayer:number;turn:number;revision:number;dice:number[];robber:number;winner?:number;discardCount:number;trade?:Offer;broadcast?:Broadcast;history:Event[];longestRoad?:number;largestArmy?:number;ratios:number[]}
export interface Snapshot {version:1;type:'snapshot';room:string;matchID:string;sequence:number;eventSequence:number;viewer:number;host:number;mode:'balanced'|'variable';seats:{id:string;name:string;color:number;difficulty?:Difficulty;empty:boolean;ready:boolean;connected:boolean}[];game?:Game}
export interface Command {version:1;room:string;id:string;sequence:number;operation:string;action?:Action;seat?:number;difficulty?:Difficulty;ready?:boolean;color?:number;mode?:string}
export const equation = (owned:number, amount:number, incoming=false) => amount ? `${owned} ${incoming?'+':'−'} ${amount} = ${owned+(incoming?amount:-amount)}` : String(owned);
export function sameAction(a:Action,b:Action) {return a.type===b.type&&a.index===b.index&&a.resource===b.resource&&a.otherResource===b.otherResource&&a.card===b.card&&a.accept===b.accept;}
export const zero = () => [0,0,0,0,0];
/** Playback presentation timings in ms, indexed by speed: Slow, Normal, Fast, Instant.
 *  step: minimum gap between showing consecutive opponent or bot moves; maxLag: skip ahead once the view is this far behind. */
export const speeds = ['Slow','Normal','Fast','Instant'];
export const playback = {step:[1800,1100,600,0], delta:[7000,4500,2500,0], glow:[6000,4000,2200,0], fade:[900,600,300,1], maxLag:20000};
export function validExchange(hand:number[],give:number[],take:number[]) {return give.some(x=>x>0)&&take.some(x=>x>0)&&give.every((x,i)=>Number.isSafeInteger(x)&&x>=0&&x<=hand[i]&&(!x||!take[i]))&&take.every(x=>Number.isSafeInteger(x)&&x>=0&&x<=1000000);}

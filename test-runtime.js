'use strict';
const fs=require('node:fs'),vm=require('node:vm'),assert=require('node:assert/strict');
const code=fs.readFileSync(require('node:path').join(__dirname,'spotify-uncensor.js'),'utf8');
const uri=n=>'spotify:track:'+String(n).padStart(22,'0');
const track=(n,extra={})=>({uri:uri(n),name:'Тест',artists:[{name:'Исполнитель'}],duration_ms:180000,explicit:false,...extra});
const graph=t=>({item:{data:{uri:t.uri,name:t.name,artists:{items:t.artists.map(a=>({profile:a}))},contentRating:{label:t.explicit?'EXPLICIT':'NONE'},duration:{totalMilliseconds:t.duration_ms},playability:{playable:true},albumOfTrack:{name:'Альбом'}}}});
const sleep=ms=>new Promise(r=>setTimeout(r,ms));
function setup(settings,initial,search=async()=>[],localAudio={}) {
  const calls=[],notices=[],listeners={},storage={},menuItems=new Map();
  const nativeVolumes=[],audioPlays=[];
  const playback={
    volume:0.5,
    get _volume(){return this.volume;},
    set _volume(value){this.volume=value;},
    async setVolume(value){nativeVolumes.push(value);this._volume=value;},
    emitVolume(){},
  };
  const context={console,URL,Blob,AbortController,atob,setTimeout,clearTimeout,setInterval,clearInterval,
    __spotifyUncensorLocalAudio:localAudio,
    Audio:class{
      constructor(){this.readyState=4;this.duration=91;this.currentTime=0;this.paused=true;this.volume=1;}
      addEventListener(){}
      async play(){this.paused=false;audioPlays.push(this.volume);}
      pause(){this.paused=true;}
      removeAttribute(){}
      load(){}
    },
    document:{createElement:()=>({}),head:{append(){}},addEventListener(){}},
    Spicetify:{Player:{data:{item:initial},getDuration:()=>180000,addEventListener:(event,fn)=>listeners[event]=fn,
      isPlaying:()=>true,getProgress:()=>0,
      playUri:async uri=>{calls.push(uri);context.Spicetify.Player.data.item={...track(2),uri};listeners.songchange();}},
      Platform:{PlaybackAPI:playback},
      CosmosAsync:{get:async()=>{throw Error('not used');}},
      GraphQL:{Definitions:{searchTracks:'searchTracks'},Request:async()=>({data:{searchV2:{tracksV2:{items:(await search()).map(graph)}}}})},
      ContextMenu:{Item:class{
        constructor(label,action,visible){this.label=label;this.visible=visible;}
        register(){menuItems.set(this.label,this.visible);}
      }},Topbar:{Button:class{}},
      LocalStorage:{get:k=>k.endsWith('settings:v1')?JSON.stringify(settings):storage[k],set:(k,v)=>storage[k]=v},showNotification:m=>notices.push(m)}};
  vm.runInNewContext(code,context);
  return {calls,notices,nativeVolumes,audioPlays,playback,menuItems,change:t=>{context.Spicetify.Player.data.item=t;listeners.songchange();}};
}
(async()=>{
  let t=setup({mappings:{[uri(1)]:{target:uri(2)}}},track(1));
  const showOriginalSearch=t.menuItems.get('Uncensor: найти оригинал');
  assert.equal(showOriginalSearch([uri(1)]),true);
  assert.equal(showOriginalSearch([uri(1),uri(2)]),false);
  assert.equal(showOriginalSearch(['spotify:local:Artist:Album:Track:180']),false);
  await sleep(900);assert.deepEqual(t.calls,[uri(2)]);
  t=setup({inferredAuto:true},track(1),async()=>[track(2,{explicit:true})]);
  await sleep(900);assert.deepEqual(t.calls,[uri(2)]);
  t=setup({inferredAuto:false},track(1),async()=>[track(2,{explicit:true})]);
  await sleep(550);assert.deepEqual(t.calls,[]);assert.ok(t.notices.length);
  t=setup({inferredAuto:true},track(1),async()=>{await sleep(600);return [track(2,{explicit:true})];});
  await sleep(450);t.change(track(3,{name:'Другая запись'}));await sleep(1500);assert.deepEqual(t.calls,[]);
  t=setup({enabled:false,mappings:{[uri(1)]:{target:uri(2)}}},track(1));
  await sleep(550);assert.deepEqual(t.calls,[]);
  const diktor='spotify:track:48HoclDVV0uNnDx1PAR7oh';
  t=setup({}, {uri:diktor}, undefined, {[diktor]:'SUQz'});
  await sleep(250);
  const volumeWhilePlaying=t.playback._volume;
  t.change(track(3));
  assert.deepEqual(t.audioPlays,[0.125]);
  assert.deepEqual(t.nativeVolumes,[0,0.5]);
  assert.equal(volumeWhilePlaying,0.5);
  console.log('PASS: confirmed mapping, inferred opt-in, suggestion-only mode, stale search guard, disabled mode (mocked Spotify runtime).');
})().catch(err=>{console.error(err);process.exitCode=1;});

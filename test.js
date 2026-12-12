'use strict';
const assert=require('node:assert/strict');
const fs=require('node:fs');
const C=require('./spotify-uncensor.js');
const sine = amplitude => {
  const samples = Float32Array.from({length: 96000}, (_, i) =>
    i < 48000 ? amplitude * Math.sin(2 * Math.PI * 1000 * i / 48000) : 0);
  return C.measureLoudness({length: samples.length, numberOfChannels: 2, getChannelData: () => samples});
};
const quiet = sine(0.1);
const loud = sine(0.4);
assert.ok(Math.abs((loud.lufs - quiet.lufs) - 20 * Math.log10(4)) < 0.02);
assert.ok(C.loudnessGain(quiet, -14) > 1);
assert.ok(C.loudnessGain(loud, -14) < 1);
assert.ok(Math.abs(C.loudnessGain(quiet, -14) * quiet.peak - C.loudnessGain(loud, -14) * loud.peak) < 0.001);
assert.ok(C.loudnessGain({lufs: -27, peak: 0.8}, -14) * 0.8 < 0.9);
assert.equal(C.loudnessGain(sine(0), -14), 1);
assert.equal(C.replacementGain(0.5, 1), 0.125);
assert.equal(C.replacementGain(0.5, 0.5), 0.0625);
assert.equal(C.replacementGain(0, 2), 0);
assert.equal(C.replacementGain(1, 0.75), 0.75);
const uri=n=>'spotify:track:'+String(n).padStart(22,'0');
const track=(n,extra={})=>({uri:uri(n),name:'Тестовая песня',artists:[{name:'Исполнитель'}],duration_ms:180000,explicit:false,...extra});
assert.equal(C.uriOf('https://open.spotify.com/intl-de/track/'+uri(1).split(':')[2]+'?si=test'),uri(1));
assert.equal(C.uriOf('https://example.com/track/'+uri(1).split(':')[2]),null);
assert.equal(C.uriOf('spotify:local:Artist:Album:Track:180'),'spotify:local:Artist:Album:Track:180');
assert.equal(C.titleKey('Песня — Clean Version'),C.titleKey('Песня'));
assert.notEqual(C.titleKey('Песня (Slowed)'),C.titleKey('Песня'));
const md='## Подменяемые треки\n| | [Песня](https://music.yandex.ru/track/1) | [Исполнитель](https://music.yandex.ru/artist/2) |\n## Подменяемые альбомы\n| | [Другое](https://music.yandex.ru/track/3) | [A](https://music.yandex.ru/artist/4) |';
const rows=C.parseCatalog(md);
assert.deepEqual(rows,[['Песня',['Исполнитель']]]);
const sourceUrl='https://raw.githubusercontent.com/fcensor-data/FkCensorData/main/tracks/1?v=4';
const manifest={sources:[{tracksStorages:[
  {urlTemplate:'raw.githubusercontent.com/fcensor-data/FkCensorData/main/tracks/%%',trackIds:[{id:1,v:4,durationMs:180000}]},
  {tracks:{2:'https://example.com/untrusted.mp3'}}
]}]};
assert.deepEqual(C.parseAudioCatalog(md,manifest),[['Песня',['Исполнитель'],sourceUrl,180000]]);
const artist='spotify:artist:4h8pGxEIOi7j4me1yhYxlD';
const community=C.parseCommunity({version:1,replacements:[{spotify:uri(1),audio:sourceUrl},{spotify:uri(2),target:uri(3)}],
  releases:[{artist,title:'Архив',tracks:[{title:'Оригинал',audio:sourceUrl},{title:'Ссылка',source:'https://example.com/track'},
    {title:'Недопустимый адрес',source:'javascript:alert(1)'}]}]});
assert.equal(community.replacements.get(uri(1)).url,sourceUrl);
assert.equal(community.replacements.get(uri(2)).target,uri(3));
assert.equal(community.releases.get(artist)[0].tracks.length,2);
assert.ok(C.parseCommunity(require('./catalog.json')).releases.get(artist).some(release =>
  release.tracks.some(track => track.title === 'Номера' && track.url)));
assert.equal(C.isCatalogTrack({name:'Песня',artists:[{name:'Исполнитель'}]},C.createIndex(rows)),true);
assert.equal(C.isCatalogTrack({name:'Песня',artists:[{name:'Другой'}]},C.createIndex(rows)),false);
const src=track(1);
const same=track(2,{explicit:true});
const results=C.candidates(src,[src,same,same,track(3,{explicit:true,is_playable:false}),track(4,{explicit:true,duration_ms:200000}),track(5,{explicit:true,artists:[{name:'Другой'}]}),track(6,{name:'Тестовая песня - Censored',explicit:true}),track(7,{name:'Тестовая песня (Slowed)',explicit:true})]);
assert.equal(results.length,1);assert.equal(results[0].uri,same.uri);
assert.equal(C.strictCandidate(src,results)?.uri,same.uri);
assert.equal(C.strictCandidate({...src,explicit:true},results),null);
const original = track(9,{name:'Тестовая песня — Uncensored'});
const explicitSource = {...src,explicit:true};
assert.equal(C.strictCandidate(explicitSource,C.candidates(explicitSource,[same,original]))?.uri,original.uri);
assert.equal(C.strictCandidate(src,[...results,...results])?.uri,same.uri);
assert.equal(C.strictCandidate({...src,duration_ms:0},results),null);
assert.equal(C.fromGraphTrack({uri:uri(8),name:'test',artists:{items:[{profile:{name:'ART'}}]},contentRating:{label:'EXPLICIT'},duration:{totalMilliseconds:9999},playability:{playable:true},albumOfTrack:{name:'Album'}}).explicit,true);
assert.equal(C.validMapping(uri(1),uri(1),{}),false);
assert.equal(C.validMapping(uri(1),uri(2),{[uri(2)]:{target:uri(1)}}),false);
assert.equal(C.validMapping(uri(1),uri(2),{}),true);
assert.equal(C.validMapping(uri(1),'javascript:alert(1)',{}),false);
const raw=fs.readFileSync(require('node:path').join(__dirname,'spotify-uncensor.js'),'utf8');
const catalog=JSON.parse(raw.match(/const CATALOG = (.*);\r?\n/)[1]);
assert.ok(catalog.length>2900);
assert.ok(C.createIndex(catalog).size>2000);
console.log('PASS: URI validation, catalog parser/index, version/duration matching, GraphQL normalization, cycle protection, bundled catalog: '+catalog.length+' records');

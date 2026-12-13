'use strict';
const fs = require('node:fs/promises');
const path = require('node:path');
const {buildArchiveIndex} = require('./spotify-uncensor.js');

async function main() {
  const args = process.argv.slice(2);
  const source = args[0]
    ? JSON.parse(await fs.readFile(args[0],'utf8'))
    : await fetch('https://raw.githubusercontent.com/fcensor-data/FkCensorData/main/list_v2.json', {
      signal:AbortSignal.timeout(20000),
    }).then(response => {
      if (!response.ok) throw Error('FkCensorData HTTP '+response.status);
      return response.json();
    });
  const index = buildArchiveIndex(source);
  if (index.tracks.length < 50) throw Error('The upstream archive is unexpectedly small.');
  const previous = await fs.readFile(path.join(__dirname,'archive-index.json'),'utf8').then(JSON.parse).catch(()=>null);
  if (previous?.tracks?.length && index.tracks.length < previous.tracks.length * 0.7) {
    throw Error('The archive would lose more than 30% of its entries.');
  }
  await fs.writeFile(path.join(__dirname,'archive-index.json'),JSON.stringify(index,null,2)+'\n');
  console.log(index.tracks.length+' tracks from '+new Set(index.tracks.map(track=>track.artistName)).size+' artists');
}
main().catch(error=>{console.error(error.message);process.exitCode=1;});

'use strict';
// Reproduce approved raster layers; never overwrite source or differing assets.
const fs=require('node:fs'),path=require('node:path'),http=require('node:http'),crypto=require('node:crypto');
const root=path.resolve(__dirname,'..'),assets=path.join(root,'assets/images/pets');
const sources={closed:'dolphin_mouth_closed.png',half:'dolphin_mouth_half_open.png',open:'dolphin_mouth_open.png',blink:'dolphin_blink.png'};
const names={base:'dolphin_radio_base.png',half:'dolphin_radio_half.png',open:'dolphin_radio_open.png',leftEye:'dolphin_radio_left_eye.png',rightEye:'dolphin_radio_right_eye.png',lashes:'dolphin_radio_lashes.png'};
const recipe=path.join(__dirname,'dolphin_radio_artwork.js'),sha=b=>crypto.createHash('sha256').update(b).digest('hex');
const option=name=>process.argv.find(v=>v.startsWith(name+'='))?.slice(name.length+1);
const output=path.resolve(option('--output')||assets),metadata=path.join(output,'dolphin_radio_layers.json');
function check(){
 const m=JSON.parse(fs.readFileSync(metadata));
 if(m.schema!=='yorisoi-dolphin-radio-layers-v1'||m.recipeSha256!==sha(fs.readFileSync(recipe)))throw Error('Recipe changed; review a new export separately.');
 for(const [key,file] of Object.entries(sources))if(m.sources[key].sha256!==sha(fs.readFileSync(path.join(assets,file))))throw Error('Source changed: '+file);
 for(const [key,file] of Object.entries(names)){
  const b=fs.readFileSync(path.join(output,file));if(m.layers[key].sha256!==sha(b)||b.readUInt32BE(16)!==381||b.readUInt32BE(20)!==660)throw Error('Invalid layer: '+file);
 }
 console.log('PASS: approved recipe, 4 original sources and 6 fixed-base layers verified.');
}
async function build(){
 let playwright;const candidates=[option('--playwright-module'),process.env.YORISOI_PLAYWRIGHT_MODULE,'playwright',path.join(require('node:os').tmpdir(),'yorisoi-home-browser-check/node_modules/playwright'),'/tmp/yorisoi-home-browser-check/node_modules/playwright'].filter(Boolean);
 for(const candidate of candidates){try{playwright=require(candidate);break}catch{}}
 if(!playwright)throw Error('Provide --playwright-module=/path/to/node_modules/playwright; do not add a Flutter dependency.');
 const server=http.createServer((req,res)=>{
  const key=req.url?.slice(1).replace(/\.png$/,'');
  const source=Object.hasOwn(sources,key)?sources[key]:null;
  const file=req.url==='/recipe.js'?recipe:source?path.join(assets,source):null;
  if(req.url==='/'){res.setHeader('Content-Type','text/html');res.end('<script src="/recipe.js"></script>');}
  else if(file){res.setHeader('Content-Type',file===recipe?'application/javascript':'image/png');res.end(fs.readFileSync(file));}
  else{res.statusCode=404;res.end();}
 });
 await new Promise(r=>server.listen(0,'127.0.0.1',r));let browser;
 try{
  browser=await playwright.chromium.launch({channel:'chrome',headless:true});const page=await browser.newPage();await page.goto(`http://127.0.0.1:${server.address().port}/`);
  const layers=await page.evaluate(async()=>{
   const result={};for(const [key,c] of Object.entries(await window.buildDolphinRadioLayers()))result[key]=c.toDataURL('image/png').split(',')[1];return result;
  });
  const m={schema:'yorisoi-dolphin-radio-layers-v1',visualApproval:'User approved fixed-base preview, 2026-11-29',width:381,height:660,recipeSha256:sha(fs.readFileSync(recipe)),sources:{},layers:{}};
  const files=[];for(const [key,file] of Object.entries(sources))m.sources[key]={file,sha256:sha(fs.readFileSync(path.join(assets,file)))};
  for(const [key,data] of Object.entries(layers)){const bytes=Buffer.from(data,'base64');m.layers[key]={file:names[key],sha256:sha(bytes)};files.push([path.join(output,names[key]),bytes]);}
  files.push([metadata,Buffer.from(JSON.stringify(m,null,2)+'\n')]);
  for(const [file,bytes] of files)if(fs.existsSync(file)&&!fs.readFileSync(file).equals(bytes))throw Error('Refusing to overwrite differing derived file: '+file+'; export to --output=/tmp/new-review instead.');
  fs.mkdirSync(output,{recursive:true});for(const [file,bytes] of files)if(!fs.existsSync(file))fs.writeFileSync(file,bytes,{flag:'wx'});
  console.log('Exported 6 approved fixed-base layers; original PNGs untouched.');
 }finally{if(browser)await browser.close();await new Promise(r=>server.close(r));}
}
(async()=>{if(process.argv.includes('--write'))await build();else if(process.argv.includes('--check'))check();else throw Error('Use --write or --check.');})().catch(e=>{console.error(e.message);process.exitCode=1});

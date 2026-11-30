'use strict';
const W=953,H=1651,OW=381,OH=660,states=['closed','half','open','blink'];
const clamp=x=>Math.max(0,Math.min(1,x));
function canvas(w=OW,h=OH){const c=document.createElement('canvas');c.width=w;c.height=h;return c}
async function source(name){const im=new Image();im.src=name+'.png';await im.decode();const c=canvas(W,H),ctx=c.getContext('2d',{willReadFrequently:true});ctx.drawImage(im,0,0);return {canvas:c,data:ctx.getImageData(0,0,W,H).data}}
function pigment(d,i){return d[i+3]>100&&d[i]>d[i+1]+22&&d[i]>d[i+2]+12&&d[i+1]<205}
function span(d,x,y0,y1){
 let top=-1,bottom=-1,gap=0;
 for(let y=y0;y<y1;y++){
  if(pigment(d,(y*W+x)*4)){if(top<0)top=y;bottom=y;gap=0}else if(top>=0&&++gap>3)break;
 }
 return top>=0?{top,bottom}:null;
}
function at(d,x,y){x=Math.max(0,Math.min(W-1,Math.round(x)));y=Math.max(0,Math.min(H-1,Math.round(y)));const i=(y*W+x)*4;return d.slice(i,i+4)}
function mouthLayer(src,base,name){
 const c=canvas(W,H),ctx=c.getContext('2d'),out=ctx.createImageData(W,H),d=out.data;
 const lo=622,hi=name==='half'?793:815,depth=name==='half'?.70:.65;
 for(let x=lo;x<=hi;x++){
  const a=span(src,x,450,name==='half'?565:630),b=span(base,x,440,515);if(!a||!b)continue;
  const sourceDepth=a.bottom-a.top,targetDepth=Math.min(5,sourceDepth)+Math.max(0,sourceDepth-5)*depth;
  for(let y=Math.floor(b.top-1);y<=Math.ceil(b.top+targetDepth+1);y++){
   const offset=y-b.top,sy=a.top+(offset<=5?offset:5+(offset-5)/depth);
   if(sy<a.top-1||sy>a.bottom+1)continue;
   const rgba=at(src,x,sy),r=rgba[0],g=rgba[1],blue=rgba[2];
   const ink=clamp((r-g-10)/18)*clamp((r-blue-3)/15)*clamp((223-g)/30);
   const edge=Math.min(clamp((x-lo+1)/3),clamp((hi-x+1)/3));const i=(y*W+x)*4;
   d[i]=r;d[i+1]=g;d[i+2]=blue;d[i+3]=Math.round(255*ink*edge);
  }
 }
 ctx.putImageData(out,0,0);const small=canvas();small.getContext('2d').drawImage(c,0,0,OW,OH);return small;
}
const eyes=[{cx:484,cy:382,rx:60,ry:61,source:[477,445],scale:.75,roi:[394,412,565,480]},
 {cx:829,cy:334,rx:32,ry:43,source:[759,398],scale:.63,roi:[705,371,813,424]}];
function eyePlate(base,eye){
 const c=canvas(W,H),ctx=c.getContext('2d'),out=ctx.createImageData(W,H),d=out.data;
 const {cx,cy,rx,ry}=eye;
 for(let y=Math.ceil(cy-ry);y<=cy+ry;y++){
  const ny=(y-cy)/ry;if(Math.abs(ny)>=1)continue;const dx=rx*Math.sqrt(1-ny*ny),left=cx-dx,right=cx+dx;
  let a=at(base,left-4,y),b=at(base,right+4,y);
  if(a[3]<240||a[0]<a[2]-55)a=at(base,cx,cy-ry-22);
  if(b[3]<240)b=at(base,cx-15,cy-ry-22);
  for(let x=Math.ceil(left);x<right;x++){
   const r=Math.hypot((x-cx)/rx,ny);let alpha=clamp((1-r)/.12);
   // Keep the original outer head outline/alpha unmodified near the far eye.
   if([at(base,x-4,y),at(base,x+4,y),at(base,x,y-4),at(base,x,y+4)].some(p=>p[3]<240))alpha=0;
   const t=clamp((x-left)/(right-left)),i=(y*W+x)*4;
   for(let k=0;k<3;k++)d[i+k]=a[k]*(1-t)+b[k]*t;
   d[i+3]=Math.round(alpha*base[i+3]);
  }
 }
 ctx.putImageData(out,0,0);const small=canvas();small.getContext('2d').drawImage(c,0,0,OW,OH);return small;
}
function eyelashLayer(src){
 const c=canvas(W,H),ctx=c.getContext('2d'),out=ctx.createImageData(W,H),d=out.data;
 for(const eye of eyes){
  const [sx,sy]=eye.source,[x0,y0,x1,y1]=eye.roi,s=eye.scale;
  const left=Math.floor(eye.cx+(x0-sx)*s)-1,right=Math.ceil(eye.cx+(x1-sx)*s)+1;
  const top=Math.floor(eye.cy+(y0-sy)*s)-1,bottom=Math.ceil(eye.cy+(y1-sy)*s)+1;
  for(let y=top;y<=bottom;y++)for(let x=left;x<=right;x++){
   const px=sx+(x-eye.cx)/s,py=sy+(y-eye.cy)/s;if(px<x0||px>x1||py<y0||py>y1)continue;
   const p=at(src,px,py),ink=clamp((150-Math.max(p[0],p[1],p[2]))/45),i=(y*W+x)*4;
   d[i]=p[0];d[i+1]=p[1];d[i+2]=p[2];d[i+3]=ink*p[3];
  }
 }
 ctx.putImageData(out,0,0);const small=canvas();small.getContext('2d').drawImage(c,0,0,OW,OH);return small;
}

// Approved fixed-base recipe. Local development export only, no AI/audio calls.
window.buildDolphinRadioLayers = async () => {
 const images=Object.fromEntries(await Promise.all(states.map(async s=>[s,await source(s)])));
 const base=canvas();base.getContext('2d').drawImage(images.closed.canvas,0,0,OW,OH);
 return {base,half:mouthLayer(images.half.data,images.closed.data,'half'),
  open:mouthLayer(images.open.data,images.closed.data,'open'),
  leftEye:eyePlate(images.closed.data,eyes[0]),rightEye:eyePlate(images.closed.data,eyes[1]),
  lashes:eyelashLayer(images.blink.data)};
};

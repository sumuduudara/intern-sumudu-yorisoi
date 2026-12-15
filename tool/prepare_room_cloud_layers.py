"""Extract original cloud pixels; never edit source artwork or invent clouds.
Developer-only preparation: Pillow, numpy and OpenCV. Runtime uses cached PNGs.
"""
from pathlib import Path
import hashlib
import json
import cv2
import numpy as np
from PIL import Image, ImageDraw, ImageFilter
ROOT=Path(__file__).resolve().parents[1]
# Polygons include the original feathered watercolor edge plus sky padding.
# Edge-attached clouds drift outward only, so no cropped edge enters the room.
CONFIG={
 'rabbit':[
  ('high',[(125,122),(170,95),(230,82),(275,60),(330,62),(355,88),(401,90),(440,116),(452,157),(420,187),(335,206),(240,202),(160,190),(120,170)],48,1,'free'),
  ('left',[(0,191),(45,199),(80,218),(120,225),(145,252),(194,268),(224,305),(242,349),(188,378),(94,385),(0,364)],52,2,'left'),
  ('right',[(558,178),(604,153),(648,140),(679,99),(716,85),(760,92),(790,63),(846,32),(902,34),(941,21),(941,254),(855,268),(755,265),(673,248),(614,230),(562,216)],46,2,'right'),
 ],
 'dog':[
  ('left',[(0,29),(51,31),(94,41),(112,78),(166,81),(195,108),(238,127),(262,151),(311,161),(361,183),(365,210),(299,219),(215,228),(117,215),(0,211)],48,2,'left'),
  ('high',[(596,112),(638,81),(660,43),(717,31),(755,0),(941,0),(941,169),(887,177),(824,160),(744,155),(650,153),(597,139)],38,2,'right'),
  ('right',[(778,207),(825,185),(857,175),(883,159),(941,156),(941,250),(861,247),(803,238),(775,230)],32,2,'right'),
  ('distant',[(306,585),(360,557),(405,563),(446,539),(477,541),(501,519),(544,519),(562,541),(592,548),(624,569),(663,591),(686,640),(663,710),(556,718),(435,711),(338,682)],20,2,'free'),
 ],
 'dolphin':[
  ('left',[(0,375),(35,378),(66,399),(84,436),(126,443),(153,459),(180,467),(201,493),(243,500),(269,531),(308,533),(354,550),(378,577),(368,612),(286,626),(147,632),(0,640)],48,2,'left'),
  ('right',[(624,406),(675,386),(706,363),(740,350),(780,348),(797,320),(832,311),(855,281),(886,258),(914,242),(941,234),(941,486),(860,489),(778,476),(710,469),(652,453),(619,435)],40,1,'right'),
 ],
}

def sha(p):return hashlib.sha256(p.read_bytes()).hexdigest()

def prepare(room,specs):
 source=ROOT/f'assets/images/story_list/{room}_room_background.png'
 image=Image.open(source).convert('RGB');w,h=image.size
 arrays=[];combined=np.zeros((h,w),np.uint8)
 # Preserve original trees in front of the distant Dog cloud.
 foreground=np.zeros((h,w),np.uint8)
 if room=='dog':
  rgb=np.array(image).astype(np.int16);r,g,b=rgb[:,:,0],rgb[:,:,1],rgb[:,:,2]
  foliage=((r-g>18)&(r-b>18))|((g-r>7)&(g-b>10))
  foreground[370:800]=foliage[370:800]*255
  foreground=cv2.dilate(foreground,np.ones((3,3),np.uint8))
 for name,points,amplitude,turns,edge in specs:
  shape=Image.new('L',(w,h));ImageDraw.Draw(shape).polygon(points,fill=255)
  binary=cv2.dilate(np.array(shape),cv2.getStructuringElement(cv2.MORPH_ELLIPSE,(17,17)))
  if room=='dog':binary[foreground>0]=0
  expanded=cv2.dilate(binary,cv2.getStructuringElement(cv2.MORPH_ELLIPSE,(17,17)))
  alpha=np.array(Image.fromarray(expanded).filter(ImageFilter.GaussianBlur(3)))
  alpha[binary>0]=255
  if room=='dog':alpha[foreground>0]=0
  arrays.append((name,binary,alpha,amplitude,turns,edge));combined=np.maximum(combined,binary)
 clean=cv2.inpaint(np.array(image),combined,7,cv2.INPAINT_TELEA)
 folder=ROOT/f'assets/images/story_list/room_clouds/{room}';folder.mkdir(parents=True,exist_ok=True)
 Image.fromarray(clean).save(folder/'sky.png')
 result={'schemaVersion':'yorisoi-original-cloud-layers-v1','room':room,'sourceAsset':str(source.relative_to(ROOT)),
  'sourceSha256':sha(source),'size':[w,h],'background':'sky.png','backgroundSha256':sha(folder/'sky.png'),'clouds':[]}
 composite=Image.fromarray(clean).convert('RGBA')
 for name,binary,alpha,amplitude,turns,edge in arrays:
  rgba=image.convert('RGBA');rgba.putalpha(Image.fromarray(alpha));bounds=rgba.getbbox();layer=rgba.crop(bounds)
  filename=name+'.png';layer.save(folder/filename)
  composite.alpha_composite(layer,(bounds[0],bounds[1]))
  result['clouds'].append(dict(file=filename,bounds=list(bounds),amplitude=amplitude,turns=turns,edge=edge,
    sha256=sha(folder/filename),sourcePolygon=specs[len(result['clouds'])][1]))
 if room=='dog':
  overlay=image.convert('RGBA');overlay.putalpha(Image.fromarray(foreground));bounds=overlay.getbbox()
  overlay.crop(bounds).save(folder/'foreground.png');composite.alpha_composite(overlay.crop(bounds),(bounds[0],bounds[1]))
  result['foreground']={'file':'foreground.png','bounds':list(bounds),'sha256':sha(folder/'foreground.png')}
 error=np.abs(np.array(composite.convert('RGB')).astype(int)-np.array(image).astype(int)).max()
 assert error==0,('original_reconstruction_changed',room,error)
 result['originReconstructionMaxError']=int(error)
 (folder/'manifest.json').write_text(json.dumps(result,ensure_ascii=False,indent=2)+'\n')
 print(room,'original cloud groups:',len(arrays),'origin max pixel error:',error)

if __name__=='__main__':
 for room,specs in CONFIG.items():prepare(room,specs)

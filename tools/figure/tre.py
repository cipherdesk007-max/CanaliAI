# immagine -> oggetto 3D a macchie (TripoSplat), senza rimozione dello sfondo col modello: sfondo bianco tolto dal bordo
import sys,time,gc,numpy as np,torch
sys.path.insert(0,'ts'); torch.set_num_threads(4)
import triposplat as T
from PIL import Image, ImageDraw
from safetensors.torch import load_file
C='ck/'; src,out,steps,ng=sys.argv[1],sys.argv[2],int(sys.argv[3]),int(sys.argv[4])
im=Image.open(src).convert('RGB'); a=im.copy(); w,h=a.size
for p in [(0,0),(w-1,0),(0,h-1),(w-1,h-1),(w//2,0),(w//2,h-1),(0,h//2),(w-1,h//2)]: ImageDraw.floodfill(a,p,(255,0,255),thresh=30)
m=~(np.array(a)==[255,0,255]).all(-1); im.putalpha(Image.fromarray((m*255).astype('uint8'))); print('oggetto',round(float(m.mean()),2),flush=True)
pre=T.preprocess_image(im,None,erode_radius=1); pre.save(out+'.pre.png'); g=torch.Generator().manual_seed(42); t=time.time()
d=T.load_dinov3(C+'dino_v3_vit_h.safetensors','cpu',torch.bfloat16); v=T.load_vae_encoder(C+'flux2-vae.safetensors','cpu',torch.float32)
c=T.encode_image(pre,d,v,generator=g); del d,v; gc.collect(); print('visto',round(time.time()-t),flush=True)
f=T.load_flow_model(C+'triposplat_fp16.safetensors','cpu',torch.bfloat16)
l=T.sample_latent(f,c,steps=steps,guidance_scale=3.0,shift=3.0,generator=g,callback=lambda i,n:print(i,n,round(time.time()-t),flush=True)); del f; gc.collect()
torch.save(l['latent'],out+'.lat.pt'); q=T.load_decoder(C+'triposplat_vae_decoder_fp16.safetensors','cpu',torch.float32); G=q.decode(l['latent'].float(),num_gaussians=ng); G.save_ply(out+'.ply'); G.save_splat(out+'.splat'); print('fatto',round(time.time()-t))

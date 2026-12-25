import sys,numpy as np
from PIL import Image
from scipy.ndimage import gaussian_filter
d=sys.argv[1]; o=sys.argv[2]; Image.MAX_IMAGE_PIXELS=None
for n in 'ab': Image.open(f'{d}/{n}2.ppm').save(f'{o}/{n}.jpg',quality=93,subsampling=0)
h=(np.asarray(Image.open(f'{d}/sf2.ppm')).astype(float)/255)**2
s=np.stack([gaussian_filter(h[...,i],(6,6),mode=('nearest','wrap')) for i in range(3)],-1)**.5
r=np.random.default_rng(1).random(s.shape)
Image.fromarray(np.clip(s*255+r,0,255).astype('uint8')).save(f'{o}/sfocato.png')

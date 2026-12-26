import sys
from PIL import Image
o,*f=sys.argv[1:];im=[Image.open(x) for x in f];h=900 if len(im)<=5 else 640;im=[i.resize((round(i.width*h/i.height),h),Image.LANCZOS) for i in im];c=min(len(im),5 if len(im)<=5 else 6);r=-(-len(im)//c);w=im[0].width
g=Image.new('RGB',(c*(w+6),r*(h+6)),(90,90,90))
for i,x in enumerate(im):g.paste(x,((i%c)*(w+6),(i//c)*(h+6)))
g.save(o,quality=92)

# foglio.py uscita.png colonne larghezza img1 [img2...]  (didascalie facoltative in uscita.txt, una per riga)
import sys,os,textwrap
from PIL import Image,ImageDraw,ImageFont
u,c,w=sys.argv[1],int(sys.argv[2]),int(sys.argv[3]); F=sys.argv[4:]; T=open(u+'.txt').read().split('\n') if os.path.exists(u+'.txt') else []; f=ImageFont.truetype('/usr/share/fonts/truetype/dejavu/DejaVuSans.ttf',max(11,w//19)); I=[Image.open(x).convert('RGB') for x in F]; h=max(round(w*i.height/i.width) for i in I); ext=int(w*.32) if T else 0; r=-(-len(I)//c); S=Image.new('RGB',(c*(w+8)+8,r*(h+8+ext)+8),'#1b1b1d'); d=ImageDraw.Draw(S)
for n,i in enumerate(I):
    X=8+n%c*(w+8); Y=8+n//c*(h+8+ext); S.paste(i.resize((w,round(w*i.height/i.width)),Image.LANCZOS),(X,Y))
    if n<len(T): d.multiline_text((X+3,Y+h+5),'\n'.join(textwrap.wrap(T[n],int(w/(w//19)/.62))),font=f,fill='#eee')
S.save(u) if not u.endswith('.jpg') else S.save(u,quality=90)

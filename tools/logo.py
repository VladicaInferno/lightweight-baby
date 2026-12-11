from PIL import Image, ImageDraw, ImageFont, ImageFilter
import os
RED=(225,6,0,255); WHITE=(255,255,255,255); BLACK=(0,0,0,255)
OUT='/home/claude/lwb/assets'
def mark(size, ring=True, color_plates=RED, color_bar=WHITE, bg=None, scale=1.0):
    S=size*4
    im=Image.new('RGBA',(S,S),bg or (0,0,0,0)); d=ImageDraw.Draw(im)
    c=S/2; u=S/100*scale
    if ring:
        r=46*u; w=6*u
        d.ellipse([c-r,c-r,c+r,c+r],outline=RED,width=int(w))
    # bar
    d.rounded_rectangle([c-38*u,c-2.2*u,c+38*u,c+2.2*u],radius=2*u,fill=color_bar)
    # plates (big, medium) each side
    for sgn in (-1,1):
        def rr(x0,x1,h,col):
            xa,xb=sorted([c+sgn*x0,c+sgn*x1])
            d.rounded_rectangle([xa,c-h,xb,c+h],radius=2.4*u,fill=col)
        rr(13*u,20*u,22*u,color_plates)
        rr(21.5*u,27*u,16*u,color_plates)
        rr(28.5*u,31.5*u,9*u,color_bar)  # collar
    return im.resize((size,size),Image.LANCZOS)

m=mark(512); m.save(f'{OUT}/logo_mark.png')
# launcher icon full (black bg)
icon=Image.new('RGBA',(1024,1024),BLACK); icon.alpha_composite(mark(1024,scale=0.78)); icon.save(f'{OUT}/brand/icon.png')
# adaptive foreground: content inside central 66%
fg=Image.new('RGBA',(1024,1024),(0,0,0,0)); fg.alpha_composite(mark(1024,scale=0.56)); fg.save(f'{OUT}/brand/icon_fg.png')
# splash icon (android 12: icon within 2/3 circle)
sp=Image.new('RGBA',(1152,1152),(0,0,0,0)); sp.alpha_composite(mark(1152,scale=0.6)); sp.save(f'{OUT}/brand/splash.png')
# monochrome notification icon (white on transparent)
for name,px in [('mdpi',24),('hdpi',36),('xhdpi',48),('xxhdpi',72),('xxxhdpi',96)]:
    n=mark(px,ring=False,color_plates=WHITE,color_bar=WHITE,scale=1.2)
    dd=f'/home/claude/lwb/android/app/src/main/res/drawable-{name}'; os.makedirs(dd,exist_ok=True)
    n.save(f'{dd}/ic_stat_lwb.png')
# wordmark preview / promo
font=ImageFont.truetype('/home/claude/lwb/assets/fonts/BebasNeue-Regular.ttf',150)
W=Image.new('RGBA',(1200,700),BLACK); W.alpha_composite(mark(360),(420,40)); dw=ImageDraw.Draw(W)
for txt,y,col in [('LIGHTWEIGHT',420,WHITE),('BABY!',560,RED)]:
    tw=dw.textlength(txt,font=font); dw.text(((1200-tw)/2,y-20),txt,font=font,fill=col)
W.convert('RGB').save(f'{OUT}/brand/wordmark.png')

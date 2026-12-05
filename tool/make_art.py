"""Regenerate UniRemote's original screen artwork and app marks, using Pillow."""
from pathlib import Path
from math import sin, cos, exp, pi
from random import Random
from PIL import Image, ImageChops, ImageDraw, ImageFilter
import json

root = Path(__file__).resolve().parents[1]
rng = Random(24)
w, h = 840, 450
art = Image.new('RGB', (w, h))
pixels = art.load()
for y in range(h):
    for x in range(w):
        u, v = x/w, y/h
        center = .57 - .19*cos(u*5.1) + .09*sin(u*10)
        light = exp(-((v-center)/.21)**2)
        haze = exp(-((u-.68)/.26)**2-((v-.40)/.24)**2)
        grain = rng.uniform(-1.8,1.8)
        pixels[x,y] = tuple(max(0,min(255,round(c+grain))) for c in
            (5+12*light+16*haze,12+55*light+37*haze,28+98*light+64*haze))
draw = ImageDraw.Draw(art)
# A backlit fold above the ridgeline stays legible even on the tiny TV display.
light = Image.new('RGB', art.size)
strokes = ImageDraw.Draw(light)
for i in range(72):
    t = i / 71
    points = []
    for x in range(w):
        u = x / w
        fold = .37 - .16*sin(4.2*u-.3) + .07*sin(8.3*u+1.2)
        span = .035 + .095*(.5+.5*cos(5.8*u+.7))
        points.append((x, h*(fold+t*span+.010*t*sin(20*u+t))))
    edge = exp(-6*t) + .14*exp(-18*(t-.78)**2)
    strokes.line(points, fill=(int(68*edge), int(192*edge), int(226*edge)), width=2)
art = ImageChops.add(art, light.filter(ImageFilter.GaussianBlur(8)))
art = ImageChops.add(art, light)
draw = ImageDraw.Draw(art)
for _ in range(180):
    x,y = rng.randrange(w), rng.randrange(int(h*.64))
    a=rng.randrange(45,138)
    draw.point((x,y), fill=(a//2,a*3//4,a))
# Separate contour fields wrap around the crests of three sculpted dunes.
for layer,(base,amp,phase,color) in enumerate([
    (.58,.14,1.0,(48,132,218)),(.69,.16,2.4,(56,158,235)),(.79,.14,4.1,(84,186,241))]):
    ridge=[]
    for x in range(w):
        t=x/w
        ridge.append(h*(base+amp*sin(t*7.0+phase)+.056*sin(t*14.7+phase*.7)+.07*(t-.4)))
    draw.polygon([(0,h)]+[(x,y) for x,y in enumerate(ridge)]+[(w,h)],fill=(6+layer*2,17+layer,36+layer*2))
    for j in range(75):
        z=j/74
        tint=exp(-z*(6.7-layer*.45))*(.87 if j%5 else 1)
        pts=[]
        for x in range(0,w+2,2):
            t=x/w
            y=ridge[min(x,w-1)]+(z**1.13)*h*(.54+.28*cos(t*6+phase+z))
            pts.append((x,y))
        draw.line(pts,fill=tuple(int((b+c*tint)) for b,c in zip((5,15,32),color)),width=2 if j==0 else 1)
art.save(root/'assets/signal.webp',quality=94,method=5)

def mark_image(n, background):
    s=n*3
    im=Image.new('RGBA',(s,s),(0,0,0,0))
    if background:
        d=ImageDraw.Draw(im)
        for y in range(s):
            k=(1-y/s)**2
            d.line((0,y,s,y),fill=(int(7+13*k),int(12+20*k),int(22+30*k),255))
    # Tilted twin open U tracks. Round caps and a luminous terminal form the identity.
    d=ImageDraw.Draw(im)
    def path(points,width,color):
        p=[(round(x*s),round(y*s)) for x,y in points]
        thick=round(width*s)
        d.line(p,fill=color,width=thick,joint='curve')
        for x,y in (p[0],p[-1]):
            d.ellipse((x-thick/2,y-thick/2,x+thick/2,y+thick/2),fill=color)
    def track(cx,cy,rx,ry,top,left):
        pts=[(cx-rx,top)]
        pts.extend((cx+rx*cos(pi-i*pi/48),cy+ry*sin(pi-i*pi/48)) for i in range(49))
        pts.append((cx+rx,left))
        return [(x+.18*(.5-y),y) for x,y in pts]
    path(track(.5,.53,.24,.20,.24,.27),.078,(73,163,255,255))
    path(track(.5,.50,.11,.107,.26,.38),.066,(200,231,255,255))
    return im.resize((n,n),Image.Resampling.LANCZOS)
icons=root/'ios/Runner/Assets.xcassets/AppIcon.appiconset'
large=mark_image(1024,True).convert('RGB')
for item in json.loads((icons/'Contents.json').read_text())['images']:
    if 'filename' in item:
        side=round(float(item['size'].split('x')[0])*int(item['scale'][0]))
        large.resize((side,side),Image.Resampling.LANCZOS).save(icons/item['filename'])
large.resize((192,192),Image.Resampling.LANCZOS).save(root/'web/icon.png')
launch=icons.parent/'LaunchImage.imageset'
for suffix,scale in [('',1),('@2x',2),('@3x',3)]:
    mark_image(88*scale,False).save(launch/('LaunchImage'+suffix+'.png'))

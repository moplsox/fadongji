"""Portside Sports Park. Metres, +Y up, open water to the north (-Z).
Run blender -b -t 2 -P tools/generate_arena.py (Blender, NumPy, Pillow).
Source and exported GLB include all generated maps, emblems and signage.
"""
from collections import defaultdict
from math import sin, cos, tau, pi, atan2, ceil, sqrt
from pathlib import Path
from tempfile import TemporaryDirectory
import json
import random
import struct

import bpy
from mathutils import Vector as V
import numpy as np
from PIL import Image, ImageDraw, ImageFont


ROOT = Path(__file__).resolve().parents[1]
OUT = ROOT / 'assets'
ID = 'harbor_sports'
SCRATCH = TemporaryDirectory()
rng = np.random.default_rng(1792)
random.seed(73)

bpy.ops.wm.read_factory_settings(use_empty=True)
bpy.context.preferences.filepaths.save_version = 0
bpy.context.scene.unit_settings.system = 'METRIC'
bpy.context.scene.unit_settings.scale_length = 1.0


def image(name, pixels, normal=False):
    path = Path(SCRATCH.name, name+'.jpg')
    if isinstance(pixels, np.ndarray):
        pixels = Image.fromarray(np.uint8(np.clip(pixels, 0, 255)))
    pixels.save(path, quality=92 if normal else 95, subsampling=0)
    asset = bpy.data.images.load(str(path))
    if normal:
        asset.colorspace_settings.name = 'Non-Color'
    asset.pack()
    return asset


def noise(n, k):
    # Periodic bilinear value noise at k cycles over the texture.
    t = np.arange(n)*k/n
    q = t.astype(int)
    s = t-q
    g = rng.standard_normal((k,k))
    a = g[:,q]*(1-s) + g[:,(q+1)%k]*s
    return a[q]*(1-s[:,None]) + a[(q+1)%k]*s[:,None]


def texture(name, rgb, tone, height):
    norm = np.stack([np.roll(height,1,axis=1)-np.roll(height,-1,axis=1),
                     np.roll(height,-1,axis=0)-np.roll(height,1,axis=0),
                     np.ones_like(height)], axis=-1)
    norm /= np.linalg.norm(norm, axis=-1, keepdims=True)
    return image(name, np.array(rgb)+tone[:,:,None]), image(name+' relief', (norm+1)*127.5, True)


def mat(name, color='ffffff', rough=.65, metal=0., maps=None, emission=0.):
    m = bpy.data.materials.new(name)
    m.use_nodes = True
    p = m.node_tree.nodes.get('Principled BSDF')
    linear = [((c/255+.055)/1.055)**2.4 for c in bytes.fromhex(color)] + [1]
    m.diffuse_color = linear
    p.inputs['Base Color'].default_value = linear
    p.inputs['Roughness'].default_value = rough
    p.inputs['Metallic'].default_value = metal
    if emission:
        p.inputs['Emission Color'].default_value = linear
        p.inputs['Emission Strength'].default_value = emission
    if maps:
        for i, img in enumerate(maps):
            tex = m.node_tree.nodes.new('ShaderNodeTexImage')
            tex.location = (-670,-480*i)
            tex.image = img
            if i:
                normal = m.node_tree.nodes.new('ShaderNodeNormalMap')
                normal.location = (-380,-480)
                m.node_tree.links.new(tex.outputs[0],normal.inputs['Color'])
                m.node_tree.links.new(normal.outputs['Normal'],p.inputs['Normal'])
            else:
                m.node_tree.links.new(tex.outputs[0],p.inputs['Base Color'])
    return m


def surfaces():
    n = 768
    fibers = rng.normal(size=(n,n))
    blades = fibers*.46 + np.roll(fibers,1,axis=0)*.48 + np.roll(fibers,2,axis=0)*.33
    nap = blades*20 + noise(n,180)*6 + noise(n,36)*4 + noise(n,9)*4 + noise(n,3)*4
    base, normal = texture('Turf light', (69,137,85), nap, blades*.212)
    dark = image('Turf dark', np.array([54,119,78])+nap[:,:,None])
    turf = (mat('Recycled turf A',rough=.92,maps=(base,normal)),
            mat('Recycled turf B',rough=.92,maps=(dark,normal)))
    granule = rng.normal(size=(384,384))
    paint = granule*8 + noise(384,9)*3 + noise(384,70)*3
    rubber = texture('Court cushion', (197,105,67), paint, granule*.07)
    blue = image('Marine border', np.array([35,119,151])+paint[:,:,None])
    hard = (mat('Cushion red', rough=.72, maps=rubber),
            mat('Cushion blue', rough=.72, maps=(blue,rubber[1])))
    n = 512
    aggregate = rng.normal(size=(n,n))
    weather = aggregate*11 + noise(n,80)*5 + noise(n,28)*4 + noise(n,6)*5
    slab = texture('Cast stone', (162,159,149), weather, aggregate*.075)
    # Precast paving with fine dark shadow lines and a bright bevel.
    dist = np.arange(n)%128
    gap = np.minimum(dist[:,None], dist[None,:])
    lines = np.where(gap <= 1, -65, np.where((gap==2)|(gap==127), 28, 0))
    plaza = texture('Promenade', (165,162,153), weather+lines, aggregate*.05+lines*.008)
    return turf, hard, mat('Limestone',maps=slab), mat('Boardwalk',maps=plaza)


def banners():
    # One sign atlas, including the clubhouse, team entrances and wayfinding.
    atlas = Image.new('RGB',(1536,8*192))
    draw = ImageDraw.Draw(atlas)
    navy, ice, coral, aqua = '#102836','#F1F2DF','#E7663E','#54D1C5'
    font = str(OUT/'fonts/NotoSansCJK-Regular.ttc')
    signs = [
        (navy, ice, '海港运动公园     PORTSIDE'),
        (navy, aqua, 'FIELDWORKS    /    05'),
        (coral, ice, '5   ×   5     FUTSAL'),
        (aqua, navy, 'BAY   ATHLETICS'),
        (navy, ice, '02      排球     VOLLEYBALL'),
        (navy, ice, '01      足球     FUTSAL'),
        (ice, navy, 'PORTSIDE      S. C.'),
        (navy, coral, '06   /   24       海港联赛')
    ]
    for j,(bg,ink,label) in enumerate(signs):
        y = j*192
        draw.rectangle((0,y,1535,y+191),fill=bg)
        for i in range(3):
            x = 37+i*39
            draw.polygon([(x,y+141),(x+36,y+50),(x+65,y+50),(x+29,y+141)],fill=ink)
        f = ImageFont.truetype(font,112,index=2)
        w = draw.textlength(label,font=f)
        if w>1240:
            f = ImageFont.truetype(font,int(112*1240/w),index=2)
        draw.text((858,y+88),label,fill=ink,font=f,anchor='mm',stroke_width=2)
    return mat('Portside identity',maps=(image('Park signage',atlas),))


turf, hard, stone, pavement = surfaces()
sign = banners()
wood = mat('Treated oak','a4744f',.69)
line = mat('Titanium oxide paint','f8f6e9',.77)
marine = mat('Anodised navy','203748',.32,.27)
galv = mat('Zinc steel','96a4a5',.37,.62)
black = mat('Dark powder coat','26343a',.52,.27)
ivory = mat('Roof enamel','e2e2d6',.45,.16)
cyan = mat('Pool blue','19858e',.36,.15)
ochre = mat('Signal orange','e86238',.40)
gold = mat('Safety yellow','ffc24f',.45)
cord = mat('Cord','eeefe7',.77)
mesh = mat('Galvanised wire','4c5a5c',.44,.37)
lamp = mat('LED','ffedd5',.29,emission=2)
collider = mat('COLLIDER_normal')


# Group by finish so each section costs one draw instead of hundreds of objects.
groups = defaultdict(list)
X,Y,Z = V((1,0,0)),V((0,1,0)),V((0,0,1))


def face(m, pts, uv=None):
    if uv is None and m in (stone,pavement,terrain_asphalt,harbor_pavers,bitumen):
        normal = (V(pts[1])-V(pts[0])).cross(V(pts[2])-V(pts[0]))
        axis = max(range(3),key=lambda i: abs(normal[i]))
        cols = [(2,1),(0,2),(0,1)][axis]
        uv = [(p[cols[0]]/3.2,p[cols[1]]/3.2) for p in pts]
    groups[m].append((pts,uv))


def panel(m, c, width, height, u=1, v=1, idx=None):
    c, a, b = V(c), V(width)*.5, V(height)*.5
    pts = (c-a-b,c+a-b,c+a+b,c-a+b)
    uv = [(0,0),(u,0),(u,v),(0,v)]
    if idx is not None:
        y0, y1 = 1-(idx+.98)/8,1-(idx+.02)/8
        uv = [(0,y0),(1,y0),(1,y1),(0,y1)]
    face(m,pts,uv)


def box(m,c,size,solid=False):
    a,b,h = X*(size[0]/2), Y*(size[1]/2), Z*(size[2]/2)
    c = V(c)
    for i,j,k in [(a,b,h),(b,h,a),(h,a,b)]:
        face(m,(c+k-i-j,c+k+i-j,c+k+i+j,c+k-i+j))
        face(m,(c-k+i-j,c-k-i-j,c-k-i+j,c-k+i+j))
    if solid:
        box(collider,c,size)


def rod(m,a,b,r,n=6):
    a,b=V(a),V(b)
    d=(b-a).normalized()
    i=d.orthogonal().normalized()*r
    j=d.cross(i)
    offsets=[i*cos(t*tau/n)+j*sin(t*tau/n) for t in range(n)]
    for k,l in zip(offsets[-1:]+offsets[:-1],offsets):
        face(m,(a+k,a+l,b+l,b+k))
    face(m,[a+v for v in reversed(offsets)])
    face(m,[b+v for v in offsets])


def beam(m,a,b,w,h):
    a,b=V(a),V(b)
    d=(b-a).normalized()
    i=d.cross(Y if abs(d.y)<.99 else X).normalized()
    j=d.cross(i)
    i*=w/2
    j*=h/2
    offsets=[-i-j,i-j,i+j,-i+j]
    for k,l in zip(offsets[-1:]+offsets[:-1],offsets):
        face(m,(a+k,a+l,b+l,b+k))
    face(m,[a+v for v in reversed(offsets)])
    face(m,[b+v for v in offsets])


def net(m,start,horiz,vert,mesh_size,gauge):
    # Real open geometry. The two-sided thin tapes produce stable silhouettes.
    start,horiz,vert = V(start),V(horiz),V(vert)
    for a,b in [(horiz,vert),(vert,horiz)]:
        n = round(a.length/mesh_size)
        for i in range(n+1):
            p=start+a*i/n
            panel(m,p+b*.5,b,a.normalized()*gauge)


def floor(m,x,z,w,d,y=.006):
    panel(m,(x,y,z),X*w,-Z*d,w/4,d/4)


def circle(x,z,r,start=0,end=tau,thick=.08):
    n = max(8,ceil((end-start)*r*5))
    def p(angle,r):
        return (x+cos(angle)*r,.008,z+sin(angle)*r)
    for i in range(n):
        a = start+(end-start)*i/n
        b = start+(end-start)*(i+1)/n
        hi,lo = r+thick/2,r-thick/2
        face(line,(p(a,lo),p(b,lo),p(b,hi),p(a,hi)))


def spot(x,z,r):
    face(line,[(x+cos(i*tau/20)*r,.009,z-sin(i*tau/20)*r) for i in range(20)])


def futsal():
    # The turf joins are flush with the adjacent paving. Only paint sits above Y=0.
    for i in range(14):
        floor(turf[i%2],0,-19.5+i*3,25,3,0)
    floor(line,0,0,20,.08)
    circle(0,0,3)
    spot(0,0,.13)
    for s in (-1,1):
        floor(line,s*10,0,.08,36)
        floor(line,0,s*18,20,.08)
        # Six metre arcs, second penalty and substitution marks.
        floor(line,0,s*12,3,.08)
        for distance in (8,12):
            spot(0,s*distance,.11)
        for e in (-1,1):
            angle = atan2(-s,e)-pi/4
            circle(e*1.5,s*18,6,angle,angle+pi/2)
            circle(-e*10,s*18,.25,angle,angle+pi/2)
            floor(line,e*10,s*5,.72,.08)
            floor(line,e*10,s*10,.72,.08)
            floor(line,e*5,s*8,.08,.30)
        goal(s)


def goal(s):
    z = 18*s
    for e in (-1,1):
        x=1.54*e
        for i in range(10):
            box(ochre if i%2==0 else line,(x,.1+i*.2,z),(.08,.20,.08))
        box(collider,(x,1,z),(.08,2,.08))
        rod(galv,(x,2,z),(x,2,z+.84*s),.023)
        rod(galv,(x,2,z+.84*s),(x,.025,z+1.22*s),.023)
        rod(galv,(x,.025,z+1.22*s),(x,.025,z),.028)
        # The sides taper toward the top of the goal.
        for i in range(12):
            p=V((x+.003*e,0,z+1.22*s*i/11))
            d=V((0,2,-.38*s*i/11))
            panel(cord,p+d*.5,d,Z*.009)
        for i in range(21):
            d=(1.22-.019*i)*s
            panel(cord,(x,i*.1,z+d/2),Z*d,Y*.009)
        box(marine,(1.595*e,1,z+s*.012),(.035,2,.089))
        box(marine,(1.551*e,1,z+s*.061),(.12,2,.045))
        box(collider,(x,1,z+s*.62),(.02,2,1.24))
    for i in range(15):
        box(ochre if i%2==0 else line,(-1.54+(i+.5)*3.08/15,2.04,z),(3.08/15,.08,.08))
    box(marine,(0,2.097,z+s*.014),(3.217,.034,.091))
    box(marine,(0,2.06,z+s*.066),(3.222,.091,.04))
    box(collider,(0,2.04,z),(3.16,.08,.08))
    rod(galv,(-1.54,.025,z+1.22*s),(1.54,.025,z+1.22*s),.026)
    net(cord,(-1.54,2,z),3.08*X,.84*s*Z,.103,.008)
    net(cord,(-1.54,0,z+1.22*s),3.08*X,Y*2-.38*s*Z,.103,.008)
    box(collider,(0,2,z+s*.45),(3.08,.035,.91))
    beam(collider,(0,.01,z+1.22*s),(0,2,z+.84*s),3.08,.024)


def volleyball():
    x = 24
    floor(hard[0],x,0,9,18,0)
    for e in (-1,1):
        floor(hard[1],x+e*6.25,0,3.5,25,0)
        floor(hard[1],x,e*10.75,9,3.5,0)
        floor(line,x,9*e,9,.05)
        floor(line,x,3*e,9,.05)
        floor(line,x+4.5*e,0,.05,18)
        for s in (-1,1):
            floor(line,x+s*4.5,9.275*e,.05,.15)
            for i in range(5):
                floor(line,x+s*(4.75+.35*i),e*3,.15,.05)
    floor(line,x,0,9,.05)
    net(black,(19.15,1.24,0),X*9.7,Y,.10,.012)
    for y in (1.28,2.20):
        box(line,(x,y,0),(9.78,.08,.023))
        box(marine,(x,y+(.044 if y<2 else -.044),0),(9.78,.018,.022))
    box(collider,(x,1.72,0),(9.78,1.04,.032))
    for e in (-1,1):
        a=x+e*5.15
        rod(galv,(a,0,0),(a,2.59,0),.05,12)
        rod(marine,(a,.04,0),(a,1.9,0),.14,16)
        for h in (.16,1.71,1.79):
            rod(cyan,(a,h,0),(a,h+.038,0),.142,16)
        box(collider,(a,1.3,0),(.26,2.6,.26))
        for y in (2.22,1.25):
            rod(black,(a,y,0),(x+e*4.86,y,0),.009)
        for i in range(10):
            h=2.11+i*.095
            rod(ochre if i%2==0 else line,(x+e*4.50,h,0),(x+e*4.50,h+.095,0),.014)
        box(line,(x+4.49*e,1.73,0),(.055,1,.027))


# Shared district materials. The first 3.2 metres of each tile are registered
# globally so that roads and sidewalks stay continuous at intersections.
def district_finishes():
    n = 512
    mix = rng.normal(size=(n,n))
    age = mix*12+noise(n,140)*5+noise(n,17)*3+noise(n,5)*2.7
    tar = texture('Tar and stone',(68,71,72),age,mix*.12+noise(n,80)*.055)
    i,j = np.indices((n,n))
    row = i//32
    gap = np.minimum(i%32,(j+row%2*32)%64)
    seams = np.where(gap==0,-58,np.where(gap==1,19,0))
    variation = rng.normal(size=(16,8))[row,((j+row%2*32)//64)%8]
    paving = texture('Clay pavers',(165,127,103),age*.67+variation*7+seams,mix*.049+seams*.007)
    joint = np.where(i%128<3,-11,np.where(i%128==3,32,0))
    roofing = texture('Felt',(73,80,84),age*.63+joint,mix*.046+joint*.007)
    return (mat('Asphalt',rough=.87,maps=tar),mat('Herringbone',rough=.84,maps=paving),
            mat('Bituminous roof',rough=.76,maps=roofing))


terrain_asphalt,harbor_pavers,bitumen = district_finishes()


def street_graphics():
    atlas = Image.new('RGB',(1536,8*192))
    draw = ImageDraw.Draw(atlas)
    font = str(OUT/'fonts/NotoSansCJK-Regular.ttc')
    board = [
        ('#113849','A   海港运动公园     PORTSIDE'),
        ('#1e635f','B   滨海步道     SEAWALK'),
        ('#ad522f','C   货运码头     WEST QUAY'),
        ('#19416a','D   东岸市集     EAST MARKET'),
        ('#246442','E   南湾绿地     SOUTH PARK'),
        ('#13344c','06    观景栈桥     PIER'),
        ('#ad522f','20     公园慢行     SLOW'),
        ('#213b4d','深水区      DEEP  WATER'),
    ]
    for idx,(fill,label) in enumerate(board):
        y = idx*192
        draw.rectangle((0,y,1535,y+191),fill=fill)
        draw.rounded_rectangle((8,y+8,1527,y+183),radius=18,outline='#f0f1de',width=4)
        f=ImageFont.truetype(font,111,index=2)
        for size in range(111,79,-4):
            if draw.textlength(label,font=f)<=1440: break
            f=ImageFont.truetype(font,size,index=2)
        draw.text((768,y+88),label,font=f,anchor='mm',fill='#f0f1de')
    return mat('Neighbourhoods',maps=(image('Wayfinding',atlas),))


street_sign = street_graphics()


def base():
    # One flat slab avoids seams and tiny steps between district collision meshes.
    box(pavement,(6,-.112,64),(272,.2,180))
    box(stone,(6,-1.66,64),(272,3,180))
    box(collider,(6,-.50,64),(272,1,180))
    # Retaining walls along the outer roads.
    for a,b in [((-129.91,0,-26),(-129.91,0,154)),((141.91,0,-26),(141.91,0,154)),
                ((-130,0,153.91),(142,0,153.91))]:
        a,b=V(a),V(b)
        for m,y,w,h in [(stone,.58,.18,1.16),(marine,1.18,.21,.045),(collider,.6,.18,1.2)]:
            beam(m,a+Y*y,b+Y*y,w,h)
        for j in range(0,round((b-a).length),6):
            p=a+(b-a).normalized()*j
            box(stone,p+Y*.65,(.33,1.3,.33))
            box(galv,p+Y*1.298,(.36,.05,.36))
    # Flush colour strips at the quayside. Leave a central break for Pier 6.
    for x0,x1 in [(-130,3),(9,142)]:
        seawall(V((x0,0,-25.85)),V((x1,0,-25.85)))
        floor(harbor_pavers,(x0+x1)*.5,-23.96,x1-x0,3.96,.004)
        floor(ochre,(x0+x1)*.5,-25.44,x1-x0,.12,.016)


def seawall(a,b):
    distance=(b-a).length
    n=ceil(distance/2.2)
    for j in range(n+1):
        p=a+(b-a)*j/n
        beam(marine,p,p+Y*1.12,.072,.071)
        box(black,p+Y*.036,(.16,.08,.15))
    for h in (.23,.48,.73,1.105):
        beam(galv,a+Y*h,b+Y*h,.058 if h>1 else .019,.05 if h>1 else .019)
    beam(collider,a+Y*.56,b+Y*.56,.07,1.12)


def signboard(p,direction,width,height,row):
    n=direction.cross(Y)
    beam(marine,p-direction*(width/2),p+direction*(width/2),.10,height)
    for s in (-1,1):
        panel(street_sign,p+n*.052*s,direction*(width-.03)*s,Y*(height-.03),idx=row)


def pier():
    # Timber tongue and a small lookout shelter. The water surface belongs to
    # the game, but this structure and its railings are fully walkable in GLB.
    box(black,(6,-.358,-42.01),(6,.62,32.04))
    box(collider,(6,-.21,-42.01),(6,.42,32.04))
    n=160
    for i in range(n):
        z=-26.01-(i+.5)*.2
        box(wood if i%7 else pier_wood,(6,-.065,z),(6,.13,.198))
    for x in (3.04,8.96):
        seawall(V((x,0,-26)),V((x,0,-57.94)))
        beam(marine,(x,-.16,-26),(x,-.16,-58),.17,.32)
        for j in range(9):
            z=-26.27-3.92*j
            rod(black,(x,-2.35,z),(x,.14,z),.195,9)
            rod(galv,(x,.14,z),(x,.21,z),.21,9)
            if j%2:
                rod(black,(x,.22,z),(x,1.315,z),.08,8)
                rod(lamp,(x,1.32,z),(x,1.46,z),.09,8)
                rod(marine,(x,1.46,z),(x,1.52,z),.114,8)
    seawall(V((3,0,-57.94)),V((9,0,-57.94)))
    signboard(V((6,.835,-57.87)),X,2.54,.36,7)
    for z in (-26.78,-50.23,-55.47):
        for x in (3.46,8.54):
            box(marine,(x,1.88,z),(.178,3.76,.178),True)
            box(galv,(x,.186,z),(.24,.372,.24))
            beam(black,(x,2.58,z),(x+(6-x)*.35,3.55,z),.10,.10)
        box(black,(6,3.6,z),(5.82,.245,.18))
    signboard(V((6,3.373,-26.649)),X,5.17,.656,5)
    for i in range(21):
        box(pier_wood,(6,3.815,-49.875-.3*i),(5.89,.175,.176))
    for x in (3.65,8.35):
        box(wood,(x,.44,-52.81),(.55,.117,3.57))
        box(collider,(x,.25,-52.81),(.55,.50,3.57))
        for s in (-1,1):
            box(marine,(x,.21,-52.81+s*1.606),(.46,.42,.14))


pier_wood = mat('Salt weathered ipe','90613c',.83)


def streetlamp(p,d):
    box(stone,p+Y*.12,(.40,.24,.40),True)
    rod(galv,p,p+Y*1.35,.116,7)
    rod(marine,p+Y*1.34,p+Y*6.22,.081,7)
    beam(collider,p,p+Y*6.22,.187,.187)
    beam(marine,p+Y*5.924,p+Y*6.46+d*1.75,.114,.126)
    beam(galv,p+Y*5.214,p+Y*6.23+d,.064,.06)
    beam(black,p+Y*6.46+d*1.68,p+Y*6.46+d*2.68,.396,.18)
    beam(lamp,p+Y*6.366+d*1.76,p+Y*6.366+d*2.51,.311,.025)
    for dy in (1.02,1.17):
        rod(gold,p+Y*dy,p+Y*(dy+.052),.118,7)


def road(origin,axis,side,start,end,crossings,intersections):
    # Keep the stripe endpoints away from crosswalks, intersections and grates.
    def at(t,across=0): return origin+axis*t+side*across

    def patch(m,t,across,length,width,y):
        panel(m,at(t,across)+Y*y,axis*length,side*width,length/4,width/4)

    def clear(t,w,back=0):
        return all(abs(t-i)>w+back for i in crossings) and all(abs(t-i)>w+4.1 for i in intersections)

    patch(terrain_asphalt,(start+end)*.5,0,end-start,7.16,.009 if axis==X else .005)
    for j in range(start+2,end-1,4):
        if clear(j,2.15,1.8):
            patch(ivory,j,0,1.94,.124,.021)
    for sign_lane in (-1,1):
        for j in range(start+1,end,2):
            if clear(j,1.01,1.7):
                patch(roadpaint,j,3.301*sign_lane,2.0,.105,.021)
            if clear(j,1.1,2.33):
                # A low granite kerb with ramped breaks for the zebra crossing.
                p=at(j,3.625*sign_lane)
                beam(stone,p-axis*.995+Y*.052,p+axis*.995+Y*.052,.231,.118)
                beam(collider,p-axis*.995+Y*.055,p+axis*.995+Y*.055,.23,.110)
        for j in range(start+9,end-6,17):
            if not clear(j,1.33,2.5): continue
            # Sewer grates are flush, the nearby run of paint is worn away.
            patch(black,j,3.086*sign_lane,.70,.33,.026)
            for k in range(9):
                patch(galv,j+(k-4)*.073,3.086*sign_lane,.022,.32,.028)
        for j in range(start+10+(7 if sign_lane==1 else 0),end-3,19):
            if not clear(j,3,1.4): continue
            # Roadside furniture stays off the adjoining building plots.
            if axis==X and origin.z==150 and sign_lane<0: continue
            streetlamp(at(j,3.86*sign_lane),-side*sign_lane)
    for t in crossings:
        for i in range(-5,6):
            patch(whitewash,t,i*.615,3.28,.334,.03)
        for e in (-1,1):
            patch(whitewash,t+2.55*e,e*1.61,.24,3.22,.03)
    for t in intersections:
        for e in (-1,1):
            if not start+7 < t+7*e < end-7: continue
            patch(whitewash,t+5.8*e,e*1.61,.27,3.22,.024)
            if not clear(t+10*e,1.66,1.88): continue
            patch(whitewash,t+10*e,e*1.61,2.07,.146,.024)
            p=at(t+9.38*e,e*1.61)+Y*.025
            face(whitewash,[p-side*.51,p+side*.51,p-axis*(1.78*e)])


whitewash=mat('Crosswalk mineral paint','d8d6c9',.96)
roadpaint=mat('Faded ochre','dfaa44',.89)


def neighbourhoods():
    # Local east and west streets connect to district-specific courtyards.
    road(X*(-26),Z,X,-21,153,[0,65,77,98,109,128],[30,150])
    road(X*37,Z,X,-21,153,[0,65,77,98,122,128],[30,150])
    road(Z*30,X,-Z,-127,139,[-106,-65,-44,6,15,88],[-26,37])
    road(Z*150,X,-Z,-127,139,[-106,-65,6,88],[-26,37])
    # Broad, column-free openings at the park entrance support trucks and karts.
    x=6
    def south_gate():
        for e in (-1,1):
            p=V((x+4.15*e,0,24.64))
            box(black,p+Y*2.414,(.275,4.83,.335),True)
            box(ochre,p+Y*.42,(.375,.84,.38))
            box(galv,p+Y*4.65,(.364,.86,.574))
            beam(black,p+Y*3.28,p+Y*4.676-X*1.454*e,.158,.131)
        box(marine,(x,5.068,24.64),(9.52,.928,.096))
        box(ivory,(x,5.582,24.64),(9.81,.151,.642))
        signboard(V((x,5.062,24.64)),X,8.412,1.022,0)
        box(collider,(x,5.06,24.64),(9.52,1.022,.46))
    south_gate()
    for x,z,idx in [(-31,24.23,2),(43,24.28,3),(13.15,35.1,4),
                    (34,22.96,6),(-21.8,-22.59,1),(-29.8,144.4,6),(34.4,142.84,6)]:
        p=V((x,0,z))
        box(marine,p+Y*1.47,(.12,2.94,.13),True)
        signboard(p+Y*2.94,X,3.93,.55,idx)
    pier()


def district_sources():
    # Each add-on draws into this exporter's groups. Local variables stay private.
    for block in ('west','east','south'):
        path = ROOT / 'tools' / f'harbor_{block}.py'
        if path.is_file():
            scope = dict(globals(), __file__=str(path))
            exec(compile(path.read_text(encoding='utf-8'), str(path), 'exec'), scope)


def fence(a,b,h,ads=False):
    a,b=V(a),V(b)
    direction=(b-a).normalized()
    side=direction.cross(Y)
    w=(b-a).length
    n=ceil(w/2.5)
    for i in range(n+1):
        p=a+(b-a)*i/n
        rod(marine,p,p+Y*h,.039)
        box(black,p+Y*.05,(.135,.10,.135))
        box(galv,p+Y*h,(.087,.04,.087))
    beam(marine,a+Y*h,b+Y*h,.052,.045)
    if h>2:
        beam(marine,a+Y*2,b+Y*2,.036,.048)
    t=.79 if ads else .14
    beam(marine,a+Y*(t/2),b+Y*(t/2),.1,t)
    beam(galv,a+Y*t,b+Y*t,.12,.028)
    net(mesh,a+Y*t,b-a,Y*(h-t),.135,.0055)
    beam(collider,a+Y*(h/2),b+Y*(h/2),.095,h)
    if ads:
        k=5 if w>23 else round(w/5.8)
        for i in range(k):
            if k==5 and i==2:
                continue  # Dark backdrop behind the goal mouth.
            idx=(0,5,1,2,3,7)[i%6] if a.x<15 else (0,4,3,6,7,1)[i%6]
            center=a+(b-a)*(i+.5)/k+Y*.415
            for s in (1,-1):
                panel(sign,center+side*s*.056,direction*(w/k-.085)*s,Y*.667,idx=idx)


def railings():
    # Walk-through access at midfield and the side gates to the promenade.
    for s in (-1,1):
        fence((-12.45*s,0,-20.95*s),(12.45*s,0,-20.95*s),3.85,True)
        fence((12.45*s,0,-20.95*s),(12.45*s,0,-2.25*s),2.9 if s==1 else .98,True)
        fence((12.45*s,0,2.25*s),(12.45*s,0,20.95*s),2.9 if s==1 else .98,True)
        fence((24-7.94*s,0,-12.46*s),(24+7.94*s,0,-12.46*s),3.25,True)
        fence((24+7.94*s,0,-12.46*s),(24+7.94*s,0,-2.25*s),2.55)
        fence((24+7.94*s,0,2.25*s),(24+7.94*s,0,12.46*s),2.55)


def shell_seat(x,y,z,finish):
    # One moulded shell with a rounded back and a bolted pedestal.
    profile = [(.21,.365,.19),(.16,.404,.223),(-.105,.383,.211),(-.171,.421,.211),
               (-.218,.628,.222),(-.239,.754,.213),(-.232,.795,.178)]
    if x>0: profile = [(-a,b,c) for a,b,c in profile]
    for (x0,y0,w0),(x1,y1,w1) in zip(profile,profile[1:]):
        face(finish,[(x+x0,y+y0,z-w0),(x+x1,y+y1,z-w1),
                     (x+x1,y+y1,z+w1),(x+x0,y+y0,z+w0)])
    box(black,(x,y+.195,z),(.105,.39,.074))


def stand():
    # A 384-seat cantilever grandstand. Five 1.52m access aisles
    # with half-depth treads interrupt the eight rows of shell seats.
    for sign_z in (-1,1):
        for bay in range(2):
            z=sign_z*(4.57+8.28*bay)
            for row in range(8):
                x=-14.04-.865*row
                y=.36*(row+1)
                box(stone,(x,y/2,z),(.865,y,6.76),True)
                box(marine,(x+.431,y-.23,z),(.015,.063,6.76))
                rod(black,(x-.05,y+.285,z-3.31),(x-.05,y+.285,z+3.31),.034)
                for j in range(12):
                    p=z+(j-5.5)*.556
                    swatch=sin(p*.48+row*.89)+random.uniform(-.31,.31)
                    m=ochre if swatch>1.16 else (ivory if swatch>.67 else (cyan if swatch>-.45 else marine))
                    shell_seat(x-.044,y,p,m)
                box(collider,(x-.075,y+.34,z),(.39,.68,6.58))
    for z in (-17.065,-8.71,0,8.71,17.065):
        for step in range(16):
            x=-13.824-.4325*step
            y=.18*(step+1)
            box(stone,(x,y*.5,z),(.4325,y,2.38 if not z else 1.52),True)
            box(gold,(x+.174,y+.006,z),(.065,.01,2.21 if not z else 1.42))
        if z:
            side=z+(.67 if z>0 else -.67)
            for i in range(5):
                x=-13.94-i*1.57
                y=.14+i*.658
                rod(galv,(x,y,side),(x,y+.96,side),.022)
            rod(galv,(-13.84,1.058,side),(-20.32,3.768,side),.03)
    box(stone,(-21.33,1.44,0),(1.62,2.88,35.66),True)
    box(marine,(-22.04,4.58,0),(.20,3.4,35.66),True)
    for i in range(31):
        z=(i-15)*1.14
        box(black,(-21.88,4.59,z),(.135,3.41,.048))
    for z in (-13,-4.3,4.3,13):
        panel(sign,(-21.78,4.75,z),-Z*6.75,Y*.86,idx=0 if z>0 else 6)
    # Steel knife-edge cantilevers, tie bars and aluminium soffit cassettes.
    for i in range(7):
        z=i*5.92-17.76
        box(black,(-21.16,4.72,z),(.245,3.68,.235),True)
        box(galv,(-21.16,2.95,z),(.45,.18,.45))
        beam(marine,(-22.45,6.45,z),(-11.9,7.85,z),.154,.27)
        beam(marine,(-21.18,5.25,z),(-11.9,7.84,z),.14,.16)
        for j in range(8):
            x=-21.18+j*1.045
            h=5.25+.292*j
            beam(galv,(x,h,z),(x+1.045,6.77+j*.139,z),.07,.07)
            beam(galv,(x,h,z),(x,6.58+j*.139,z),.07,.07)
        beam(black,(-21.14,5.22,z),(-19.5,4.51,z),.125,.14)
        for s in (-1,1):
            p=V((-12.15,7.71,z+s*.26))
            rod(galv,p,p-Y*.29,.032)
            box(black,p-Y*.34,(.35,.22,.40))
            panel(lamp,p-Y*.458,X*.29,Z*.31)
    for j in range(11):
        x=-22.35+j*1.014
        h=6.65+j*.1345
        box(black,(x,h,0),(.083,.093,36.26))
    for i in range(54):
        z=(i-26.5)*.67
        beam(ivory,(-22.5,6.784,z),(-11.78,8.197,z),.671,.114)
        beam(galv,(-22.5,6.89,z-.335),(-11.78,8.302,z-.335),.034,.1)
    beam(collider,(-22.5,6.784,0),(-11.78,8.197,0),36.18,.114)
    box(marine,(-11.78,7.98,0),(.18,.58,36.36))
    box(ochre,(-11.66,7.731,0),(.084,.085,36.36))
    for i in range(5):
        panel(sign,(-11.674,8,(i-2)*7.058),-Z*4.355,Y*.49,idx=(6,1,0,1,6)[i])
    for s in (-1,1):
        beam(marine,(-22.5,6.618,18.09*s),(-11.78,8.03,18.09*s),.145,.50)


def tower(x,z,height):
    # Catwalk, horizontal headframe, service ladder and louvred optical cells.
    place=V((x,0,z))
    front=V((0,0,1 if z<0 else -1))
    right=Y.cross(front)
    box(stone,place+Y*.275,(.88,.55,.88),True)
    box(galv,place+Y*.597,(.676,.1,.676))
    for a in (-1,1):
        for b in (-1,1):
            p=place+V((a*.26,.64,b*.26))
            rod(black,p,p+Y*.046,.04)
    rod(galv,place+Y*.635,place+Y*(height-.2),.178,12)
    rod(black,place+Y*.635,place+Y*1.43,.189,12)
    box(collider,place+Y*(height/2),(.35,height,.35))
    for i in range(int(height/.29)-5):
        mid=place+Y*(1.42+.29*i)-front*.216
        rod(black,mid-right*.222,mid+right*.222,.017,4)
    for s in (-1,1):
        a=place-right*.162*s-front*.218
        rod(galv,a+Y*1.41,a+Y*height,.016)
    for dy in (-.45,.31):
        box(marine,place+Y*(height+dy),(3.72,.12,.14))
        for i in range(6):
            p=place+Y*(height+dy)+right*((i-2.5)*.59)+front*.20
            box(black,p,(.52,.56,.29))
            panel(lamp,p+front*.166,right*.448,Y*.486)
            box(galv,p+front*.24+Y*.29,(.54,.036,.298))
            for j in (-1,0,1):
                box(marine,p+front*.181+Y*(.129*j),(.458,.014,.023))
    for s in (-1,1):
        beam(black,place+Y*(height-.48)+right*1.52*s,place+Y*(height-1.9),.065,.065)


def sidelines():
    # Opposing technical shelters, near the central entrance on the east touchline.
    for s in (-1,1):
        z=s*6.5
        x=13.79
        box(stone,(x,.077,z),(1.61,.154,6.39),True)
        for j in range(10):
            shell_seat(x,.159,z+(j-4.5)*.565,ochre if s==1 else cyan)
        box(collider,(x,.517,z),(.52,.73,5.992))
        for j in range(5):
            t=z+(j-2)*1.56
            rod(galv,(x+.65,.12,t),(x+.65,1.55,t),.044)
            rod(galv,(x+.65,1.55,t),(x+.35,2.26,t),.044)
            rod(galv,(x+.35,2.26,t),(x-.85,2.36,t),.044)
        box(marine,(x+.65,.65,z),(.095,1.04,6.238),True)
        beam(cyan if s<0 else ochre,(x+.4,2.282,z),(x-.87,2.39,z),6.41,.098)
        box(marine,(x-.859,2.325,z),(.12,.219,6.42))
        panel(sign,(x+.703,.682,z),-Z*5.8,Y*.733,idx=5)
        # Wayfinding blades at each gate.
        for a,idx in ((12.89,5),(15.56,4)):
            p=V((a,0,2.26*s))
            box(black,p+Y*1.52,(.084,3.04,.088),True)
            q=p+Y*2.86+X*(.745 if idx==5 else -.745)
            box(marine,q,(1.659,.301,.101))
            for d in (-1,1):
                panel(sign,q+Z*.052*d,X*1.60*d,Y*.24,idx=idx)
    # Perimeter drainage, inspection covers and stainless-steel bollards.
    for x,length in ((12.7,42),(15.76,25),(32.23,25),(-12.7,42)):
        box(black,(x,-.005,0),(.173,.024,length))
        for j in range(3):
            box(galv,(x+.061*(j-1),.01,0),(.021,.01,length))
        for i in range(length*2):
            box(galv,(x,.017,i/2-length/2+.25),(.166,.008,.025))
    for x in (-12,13,32):
        for s in (-1,1):
            tower(x,21.8*s,11.6 if x<20 else 9.7)
    for i in range(9):
        if i == 4: continue
        p=V((-18+i*6,0,-24.2))
        rod(marine,p,p+.91*Y,.081,10)
        rod(lamp,p+Y*.71,p+Y*.795,.083,10)
        box(collider,p+.45*Y,(.16,.90,.16))


def details():
    # The far ends of the waterfront and the small public warm-up area are
    # accessible on foot. Keep furniture outside the actual runoff zones.
    for z in (-18.4,18.4):
        for x in (18,27,31.5):
            # Anchored benches: six oiled cedar slats over steel U-frames.
            for i in range(4):
                box(wood,(x,.476,z-.182+.122*i),(2.28,.055,.11))
            for i in range(3):
                box(wood,(x,.651+.123*i,z+.278),(2.28,.105,.055))
            for e in (-1,1):
                for k in (-1,1):
                    box(marine,(x+e*.915,.213,z+k*.18),(.058,.426,.067))
                box(marine,(x+e*.915,.426,z),(.058,.062,.54))
                box(marine,(x+e*.915,.69,z+.314),(.058,.47,.056))
            box(collider,(x,.243,z),(2.28,.49,.55))
            box(collider,(x,.707,z+.28),(2.28,.47,.072))
    for s in (-1,1):
        # A stainless referee ladder with anti-slip steps and a recessed pad.
        x=17.65 if s<0 else 30.35
        z=0
        for d in (-1,1):
            a=z+d*.36
            rod(galv,(x-s*.29,0,a),(x-s*.29,1.99,a),.027)
            rod(galv,(x+s*.49,0,a),(x+s*.2,1.99,a),.027)
            rod(galv,(x-s*.29,1.99,a),(x+s*.2,1.99,a),.026)
        for i in range(6):
            box(marine,(x+s*(.46-.043*i),.215+.22*i,z),(.127,.043,.732))
        box(galv,(x,1.445,z),(.624,.06,.806))
        box(marine,(x-s*.325,.757,z),(.123,1.475,.814))
        box(cyan,(x-s*.396,1.239,z),(.045,.1,.833))
        box(collider,(x,.971,z),(.812,1.942,.814))
        # A pair of rolling equipment trunks outside the fence.
        for i in range(2):
            p=V((14.4,.326,(10+i*1.31)*s))
            box(marine,p,(.61,.5,.975),True)
            box(cyan if s<0 else ochre,p+Y*.276,(.631,.075,.992))
            box(black,p+Y*.22,(.629,.027,.991))
            for e in (-1,1):
                box(galv,p+V((e*.318,.05,0)),(.035,.049,.26))
                for j in (-1,1):
                    box(galv,p+V((e*.311,-.015,j*.463)),(.027,.46,.051))
                    q=p+V((e*.241,-.251,j*.395))
                    rod(black,q-X*.041,q+X*.041,.081,8)
        # Park lamps along the promenade.
        for i in range(3):
            p=V((32.96,0,(i*6+3)*s))
            box(black,p+Y*.18,(.27,.36,.27))
            rod(marine,p,p+Y*3.66,.065,10)
            rod(galv,p+Y*3.66,p+Y*3.86,.122,10)
            box(black,p+Y*3.93,(.527,.145,.527))
            box(lamp,p+Y*3.845,(.49,.04,.49))
            box(collider,p+Y*1.85,(.22,3.7,.22))
    # Mooring bollards, steel dock caps, yellow and black hazard stripes.
    for i in range(10):
        p=V((-21+6*i,.025,-25.37))
        box(black,p,(.483,.077,.48))
        rod(black,p,p+Y*.266,.135,12)
        rod(gold,p+Y*.266,p+Y*.302,.143,12)
        rod(black,p+Y*.303,p+Y*.364,.223,12)
        box(collider,p+Y*.189,(.36,.376,.36))
        for j in range(8):
            x=p.x+(j-3.5)*.74
            box(gold if j%2==1 else black,(x,-.11,-26.015),(.74,.236,.069))
    # Flanking wind flags. Bent leading seams keep each fabric banner supple
    # without relying on any runtime cloth simulation or alpha textures.
    for x in (18,30):
        for i in range(3):
            a=x+i*1.68
            p=V((a,.02,22.83))
            box(stone,p+Y*.142,(.552,.284,.552),True)
            rod(galv,p,p+Y*5.42,.038,10)
            rod(black,p+Y*5.44,p+Y*5.49,.064,10)
            for j in range(12):
                def fold(k,h):
                    t=k/12
                    return p + V((-t*.727,5.35-h-t*.064,.166*t+.082*sin(7*t+h*.75+i)))
                g=[fold(j,0),fold(j,3.5),fold(j+1,3.5),fold(j+1,0)]
                face((marine,ivory,ochre)[i],g)
                for l in range(3):
                    d=.3+.265*l+.265*j/12
                    k=d+.265/12
                    q=[fold(j,d),fold(j,d+.171),fold(j+1,k+.171),fold(j+1,k)]
                    face(ochre if i==1 else ivory,[v-Z*.011 for v in q])
                    face(ochre if i==1 else ivory,[v+Z*.011 for v in q])
            box(collider,p+Y*2.72,(.083,5.46,.083))


def xyz(v):
    return (v[0],-v[2],v[1])


def export():
    triangles = 0
    for mat_id,faces in groups.items():
        points,polys,coords = [],[],[]
        uv_layer = any(uv is not None for _,uv in faces)
        for pts,uv in faces:
            count = len(pts)
            start = len(points)
            polys.append(tuple(range(start,start+count)))
            points.extend(xyz(v) for v in pts)
            if uv_layer:
                coords.extend(uv or [(0.,0.)]*count)
            triangles += count-2
        geom=bpy.data.meshes.new(mat_id.name)
        geom.from_pydata(points,[],polys)
        if uv_layer:
            uv=geom.uv_layers.new(name='UVMap')
            uv.data.foreach_set('uv',np.array(coords,dtype=np.float32).ravel())
        geom.update()
        obj=bpy.data.objects.new(mat_id.name,geom)
        bpy.context.collection.objects.link(obj)
        obj.data.materials.append(mat_id)
        if mat_id == collider:
            obj.display_type='WIRE'
    print('Geometry',triangles,'triangles',len(groups),'batches')
    spawn=bpy.data.objects.new('SpawnPoint',None)
    bpy.context.collection.objects.link(spawn)
    spawn.location=xyz((0,.06,9))
    spawn['role']='player_spawn'
    bpy.context.scene['asset_id']='map.harbor_sports.v1'
    bpy.ops.wm.save_as_mainfile(filepath=str(OUT/'sources'/(ID+'.blend')),compress=True)
    path = Path(SCRATCH.name,ID+'.glb')
    bpy.ops.export_scene.gltf(filepath=str(path),export_format='GLB',export_yup=True,
                              export_extras=True,export_cameras=False,export_lights=False)
    data=path.read_bytes()
    length=struct.unpack_from('<I',data,12)[0]
    doc=json.loads(data[20:20+length])
    doc['asset']['extras']={'fieldworks_id':ID+'_v1'}
    meta=json.dumps(doc,separators=(',',':'),ensure_ascii=False).encode()
    meta+=b' '*(-len(meta)%4)
    binary=data[20+length:]
    glb=struct.pack('<4sIII4s',b'glTF',2,20+len(meta)+len(binary),len(meta),b'JSON')+meta+binary
    (OUT/'maps'/(ID+'.glb')).write_bytes(glb)
    print('Exported',ID,len(glb),'bytes',len(doc['images']),'embedded maps')


base()
futsal()
volleyball()
railings()
stand()
sidelines()
details()
neighbourhoods()
district_sources()
export()

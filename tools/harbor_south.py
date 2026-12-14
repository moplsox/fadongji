"""Tide Garden, south district. Loaded before export by generate_arena.py.

Coordinates in metres in the park's +Y up frame. Keep the axial walk x=6
and crossings z=65/98/128 unobstructed. Upper stage mark is (6,.68,121).
"""
garden_seed = random.Random(817)
rng = np.random.default_rng(817)
tri_start = sum(len(pts)-2 for batch in groups.values() for pts,_ in batch)
bronze = mat('Bronze patina', 'ad7850', .32, .55)
trim = mat('Stage gold', 'e3ae56', .28, .53)
bark = mat('Pruned oak', '594634', .97)
cedar = mat('Larch heartwood', '784731', .73)
teal = mat('Pool coping', '214858', .22, .12)
foam = mat('Spindrift', 'a6e5ef', .13, .12, emission=.33)
concrete = mat('Pale grout', 'e2dac7', .85)
brass = mat('Brass path pins', 'dba954', .4, .4)


def park_maps():
    # Wet specular highlights are broken up with crossing ripples.
    n = 512
    y,x = np.mgrid[:n,:n] * (tau/n)
    waves = np.sin(y*20+np.sin(4*x)*3)+np.sin(x*28+np.sin(7*y)*2)
    glitter = np.maximum(.0,waves-.75)**2
    relief = waves*.086 + noise(n,80)*.057
    water = mat('Tidal mosaic',rough=.145,metal=.18,
                maps=texture('Lagoon',(39,135,145),waves*10+glitter*58,relief))
    g = rng.normal(size=(n,n))
    lawn = mat('Lawn',rough=.92,maps=texture('Clover',(87,125,59),
              noise(n,5)*8+noise(n,34)*6+noise(n,98)*8+g*16,g*.17))
    planks = np.minimum(x%(tau/16),.35)
    grain = np.sin(x*131+np.cos(x*27+y)*1.15+np.sin(y*5)*.24)
    tint = noise(n,16)*4+grain*7+g*5+np.where(planks<.02,-65,0)
    deck = mat('Oiled ash',rough=.47,maps=texture('Ash',(151,89,50),tint,tint*.003))
    atlas = Image.new('RGB',(1024,384),'#103845')
    ink = ImageDraw.Draw(atlas)
    font = str(OUT/'fonts/NotoSansCJK-Regular.ttc')
    for row,title in enumerate(['潮汐公园    TIDE GARDEN','潮汐剧场    OPEN AIR','海港步道    HARBOR WALK']):
        y0 = 128*row
        ink.text((547,y0+61),title,font=ImageFont.truetype(font,63,index=2),
                 fill='#efe6d2',anchor='mm',stroke_width=1)
        for k in range(3):
            ink.line([(36+i,y0+48+17*k-10*sin(i*.086)) for i in range(78)],
                     fill='#71d2be' if k else '#ffc261',width=6)
    return water,lawn,deck,mat('Tide boards',maps=(image('Garden signs',atlas),))


water, lawn, deck, boards = park_maps()


def signboard(c, width, row, front=-1):
    c = V(c)
    box(marine,c,(width+.045,width/8+.045,.09))
    pts = [c+V((u*width/2*front,v*width/16,front*.048))
           for u,v in [(-1,-1),(1,-1),(1,1),(-1,1)]]
    y0,y1 = 1-(row+.989)/3,1-(row+.011)/3
    face(boards,pts,[(0,y0),(1,y0),(1,y1),(0,y1)])


def sweep(m, c, r0, r1, y0, y1, a=-pi, b=pi, n=48, collision=False):
    # Extruded annular sector, measured from north.
    c = V(c)
    def point(t,r,y):
        return c+V((r*sin(t),y,-r*cos(t)))
    def quad(pts):
        face(m,pts)
        if collision: face(collider,pts)
    for i in range(n):
        u,v = a+(b-a)*i/n,a+(b-a)*(i+1)/n
        lo,li = point(u,r1,y0),point(u,r0,y0)
        to,ti = point(u,r1,y1),point(u,r0,y1)
        ro,ri = point(v,r1,y0),point(v,r0,y0)
        ho,hi = point(v,r1,y1),point(v,r0,y1)
        quad((ti,hi,ho,to))
        quad((lo,to,ho,ro))
        quad((li,ri,hi,ti))
        if i == 0 and b-a < tau-.01: quad((li,ti,to,lo))
        if i == n-1 and b-a < tau-.01: quad((ri,ro,ho,hi))


def water_square():
    c = V((-5,0,51))
    # Granite edge and dark reveal. Low outside curb permits stepping up.
    sweep(stone,c,6.82,7.32,.005,.165,collision=True)
    sweep(teal,c,6.34,6.92,.01,.32,collision=True)
    sweep(concrete,c,6.28,7,.32,.395,collision=True)
    sweep(brass,c,7.28,7.31,.165,.17)
    def disk(m,r,y):
        pts = [c+V((sin(t*tau/64)*r,y,cos(t*tau/64)*r)) for t in range(64)]
        face(m,pts,[(p.x*.25,p.z*.25) for p in pts])
    disk(water,6.33,.27)
    disk(collider,6.32,.235)
    rod(stone,c+Y*.24,c+Y*.72,1.24,32)
    rod(teal,c+Y*.7,c+Y*.85,1.31,32)
    rod(collider,c+Y*.22,c+Y*.85,1.27,14)
    # Two tapered bronze sails twist around the centreline. A thin gold
    # return on each edge catches the low sun at opposite times of day.
    for s in (-1,1):
        def rib(t):
            w = sin(t*pi)**.85
            a = s*(.41+w*1.47)
            mid = c+V((a*cos(t*3.14),.84+6.5*t,a*sin(t*3.14)))
            d = V((-sin(t*3.14),0,cos(t*3.14)))
            n = d.cross(Y)*.06
            d *= .035+.67*w
            return [mid+d+n,mid-d+n,mid-d-n,mid+d-n]
        last = rib(0)
        for j in range(1,37):
            row = rib(j/36)
            for k in range(4):
                face(bronze if k%2 else trim,(last[k-1],last[k],row[k],row[k-1]))
            last = row
    # Jets are slender, slightly divergent parabolas, not solid cylinders.
    for i in range(16):
        d = V((sin(i*tau/16),0,-cos(i*tau/16)))
        start = c+d*5.47+Y*.27
        rod(bronze,start,start+Y*.085,.062)
        def jet(t):
            return start-d*(2.68+(.94 if i%2 else 0))*t+Y*(.08*(1-t)+t*(1-t)*(5 if i%2 else 8))
        for k in range(9):
            rod(foam,jet(k/9),jet((k+1)/9),.026-.0014*k,4)
        for j in range(2):
            r = .16+j*.13
            sweep(foam,jet(1),r,r+.024,-.002,.013,n=10)


def seat(x,z,axis=1):
    p = V((x,0,z))
    for s in (-1,1):
        box(black,p+V((s*.81,.24,0)),(.09,.45,.57))
        box(black,p+V((s*.81,.666,axis*.262)),(.07,.48,.055))
    for k in range(4):
        box(wood,p+V((0,.455,k*.15-.225)),(2.16,.065,.135))
    for k in range(3):
        box(wood,p+V((0,.64+k*.122,axis*.216)),(2.16,.11,.06))
    box(collider,p+Y*.245,(2.16,.49,.59))
    box(collider,p+Y*.684+Z*(axis*.23),(2.16,.45,.08))


def pergola():
    # Freestanding, curved cedar canopy, held on a pair of steel tracks.
    for i in range(9):
        z = 43.5+i*1.77
        for x in (13,23):
            foot = V((x,0,z))
            box(stone,foot+Y*.19,(.38,.38,.39),True)
            box(wood,foot+Y*1.82,(.23,3.03,.19),True)
            box(black,foot+Y*.49,(.27,.29,.228))
            beam(wood,foot+Y*2.27,foot+Y*4+X*(1 if x==13 else -1),.14,.2)
        def roof(u):
            return V((18+u*5.9,3.23+1.45*(1-u*u),z))
        for k in range(14):
            beam(wood,roof(k/7-1),roof((k+1)/7-1),.21,.3)
    for k in range(28):
        u = k*2/27-1
        c = roof(u)-Z*7.08
        box(cedar,c+Y*.24,(.186,.23,15.56))
        if k in (3,24):
            box(marine,c-Y*.18,(.19,.21,15.2))
            box(lamp,c-Y*.296,(.055,.045,14.5))
    for z in (45.26,55.89):
        for x in (15.4,20.6): seat(x,z,-1 if z<50 else 1)
    signboard((18,3.19,43.42),5.8,0)


def bandshell():
    # Raked half-circle seating leaves the axial camera lane open.
    c = V((6,0,120))
    for k in range(5):
        r = 8.2+1.32*k
        height = .225*(k+1)
        for a,b in [(-1.22,-.795),(-.717,-.19),(.19,.717),(.795,1.22)]:
            sweep(stone,c,r,r+1.318,.008,height,a,b,9,True)
            sweep(concrete,c,r,r+.12,height,height+.025,a,b,9)
            sweep(cedar,c,r+.63,r+1.09,height,height+.348,a,b,9,True)
            for j in range(3):
                lo = r+.57+.198*j
                sweep(wood,c,lo,lo+.18,height+.35,height+.432,a,b,9)
        for a,b in [(-.795,-.717),(.717,.795)]:
            sweep(stone,c,r,r+1.32,0,height,a,b,2,True)
            sweep(brass,c,r,r+.06,height,height+.022,a,b,2)
    box(stone,(6,.335,121),(20,.67,8))
    box(collider,(6,.34,121),(20,.68,8))
    floor(deck,6,121,20,8,.68)
    # Keep the three detailed treads, but give the short flight one continuous
    # walkable surface. Overlapping risers caught the capsule at running speed.
    rise, run = .17, .38
    for k in range(3):
        h = (k+1)*rise
        box(stone,(6,h*.5,116.05+run*k),(17,h,.385))
        box(trim,(6,h+.007,115.89+run*k),(17,.014,.055))
    toe = V((6,0,117-4*run))
    crest = V((6,4*rise,117))
    span = X*8.5
    face(collider,(toe-span,crest-span,crest+span,toe+span))
    for edge in (-span,span):
        face(collider,(toe+edge,crest+edge,crest+edge-Y*(4*rise)))
    box(black,(6,3.08,124.76),(20,4.82,.18),True)
    for i in range(73):
        x = i*.261+6-36*.261
        h = 4.7-.029*abs(i-36)
        box(cedar if i%3 else wood,(x,.68+h/2,124.60),(.19,h,.105))
    signboard((6,4.42,124.48),6.35,1)
    # Five glulam arches. Alternating curved roof panels and mullions.
    def roof(i,k):
        u = i/14-1
        return V((6+10.17*u,1.45+(6.99-.24*k)*sqrt(max(.0,1-u*u)),116.1+2.24*k))
    for k in range(5):
        for i in range(28):
            p,q = roof(i,k),roof(i+1,k)
            beam(wood,p,q,.26,.45)
            if k<4:
                r,s = roof(i,k+1),roof(i+1,k+1)
                z = V((0,.235,0))
                # Wear side in porcelain white, inner face marine blue.
                face(ivory,(p+z,r+z,s+z,q+z))
                face(marine,(p+z,q+z,s+z,r+z))
                if i%2==0: beam(trim,p+z*1.27,r+z*1.27,.062,.1)
        for end in (0,28):
            p=roof(end,k)
            box(stone,(p.x,.76,p.z),(.51,1.52,.6),True)
    for side in (-1,1):
        for z in (117.7,123.8):
            p = V((6+side*8.2,.68,z))
            box(black,p+Y*1.85,(.12,3.7,.12),True)
            box(black,p+Y*2.99,(.72,1.49,.62))
            for y in (2.69,3.3):
                rod(mesh,p+Y*y-Z*.29,p+Y*y-Z*.35,.26,12)
        for k in range(3):
            x = 6+side*(4.5+k*.8)
            rod(black,(x,5.6,117.1),(x,5.35,117.42),.23,10)
            rod(lamp,(x,5.35,117.42),(x,5.3,117.48),.18,10)
    rod(galv,(-.6,5.77,117.1),(12.6,5.77,117.1),.058)
    for x in (0,12): rod(galv,(x,5.75,117.1),(x,6.87,117.1),.031)


def beds():
    # Two lawns curve around a brick promenade. Native pavers remain
    # between the planted islands, not a single repeated plane of grass.
    for x in (-5.4,17.4):
        for j in range(56):
            a,b = j*tau/56,(j+1)*tau/56
            def border(angle,gain,h=.021):
                r = 1+.09*sin(angle*3)+.044*cos(angle*5)
                return V((x+sin(angle)*8.3*gain*r,h,81-cos(angle)*12.3*gain*r))
            pts = (V((x,.021,81)),border(b,1),border(a,1))
            face(lawn,pts,[(p.x*.22,p.z*.22) for p in pts])
            for lo,hi,m,h in [(1,1.035,stone,.021),(1.035,1.257,hard[0],.019),
                              (1.245,1.259,concrete,.03)]:
                pts = (border(a,lo,h),border(b,lo,h),border(b,hi,h),border(a,hi,h))
                face(m,pts,[(p.x*.25,p.z*.25) for p in pts])
    # Jogging lane with curved parallel edge stripes and regular studs.
    for side in (-1,1):
        def point(j,t,h=.026):
            return V((6+side*(22.2+1.13*sin(j*.193)+t),h,36.4+j*1.35))
        for i in range(80):
            for lo,hi,m,y in [(-1.32,1.32,hard[1],.026),(-1.27,-1.2,line,.036),(1.2,1.27,line,.036)]:
                pts = (point(i,lo,y),point(i+1,lo,y),point(i+1,hi,y),point(i,hi,y))
                if side<0: pts = pts[::-1]
                face(m,pts,[(p.x*.25,p.z*.25) for p in pts])
            if i%3==0:
                a,b=point(i,.0,.037),point(i+1,.0,.037)
                beam(line,a,a.lerp(b,.54),.057,.012)
    for z in (37.5,62,68,96,101,128,143.5):
        for x in (-6,18):
            for dx in (-3,0,3):
                floor(wood,x+dx,z,2.94,.12,.022)
    for x in (3.42,8.58):
        floor(brass,x,70.6,.044,69.2,.026)
    for x in (-7,19):
        floor(lawn,x,136,16,10.2,.018)
        for k in range(5):
            floor(stone,x,132+k*2,2.2,1.5,.029)


def leaf_cards():
    n = 384
    leaves = Image.new('RGBA',(n,n),'#567a3600')
    brush = ImageDraw.Draw(leaves)
    for j in range(66):
        a = j*tau/66
        length = garden_seed.uniform(.23,.38)
        x0,y0 = n*(.5+cos(a)*length),n*(.5+sin(a)*length)
        brush.line((n*.5,n*.57,x0,y0),fill='#63543d',width=3)
        for k in range(180):
            angle=garden_seed.random()*tau
            distance=garden_seed.uniform(1,72)
            x=x0+cos(angle)*distance
            y=y0+sin(angle)*distance
            if x<7 or x>=n-7 or y<7 or y>=n-7: continue
            s=garden_seed.uniform(.68,1.37)*(1.32-y*.0019)
            fill=tuple(int(v*s) for v in (94,128,55))+(255,)
            brush.ellipse((x-5,y-3,x+5,y+4),fill=fill)
    # Dense core with sparse leafy borders to break up the silhouette.
    for j in range(750):
        a=garden_seed.random()*tau
        r=garden_seed.uniform(0,78)
        x,y=n*.5+cos(a)*r,n*.5+sin(a)*r
        brush.ellipse((x-8,y-5,x+7,y+7),fill=garden_seed.choice(
            ['#466a39','#506e30','#668039','#5f7a3b','#375536']))
    path=Path(SCRATCH.name,'Oak leaves.png')
    leaves.save(path)
    img=bpy.data.images.load(str(path))
    img.pack()
    m=mat('Maritime oak',rough=.85,maps=(img,))
    m.blend_method='CLIP'
    m.alpha_threshold=.48
    m.use_backface_culling=False
    src=m.node_tree.nodes.get('Image Texture')
    bsdf=m.node_tree.nodes.get('Principled BSDF')
    clip=m.node_tree.nodes.new('ShaderNodeMath')
    clip.operation='GREATER_THAN'
    clip.inputs[1].default_value=.38
    m.node_tree.links.new(src.outputs['Alpha'],clip.inputs[0])
    m.node_tree.links.new(clip.outputs[0],bsdf.inputs['Alpha'])
    return m


def plant(x,z,h):
    p=V((x,0,z))
    crown=p+Y*h*.64
    rod(bark,p,crown,h*.025,7)
    box(collider,p+Y*h*.313,(h*.05,h*.63,h*.05))
    # Fan limbs into sloping clumps. Their cross-planes cast real shadows.
    for i in range(7):
        a=i*tau/7+garden_seed.uniform(-.23,.23)
        d=X*cos(a)+Z*sin(a)
        b=p+Y*h*garden_seed.uniform(.32,.6)
        e=crown+d*h*garden_seed.uniform(.16,.31)+Y*h*garden_seed.uniform(-.08,.15)
        m=b.lerp(e,.54)+d*h*.05
        rod(bark,b,m,h*.014,5)
        rod(bark,m,e,h*.008,5)
        for j in range(4):
            theta=a+j*pi*.25
            width=X*cos(theta)+Z*sin(theta)
            up=(width.cross(Y)*garden_seed.uniform(-.83,.83)+Y).normalized()
            panel(leaf,e+Y*h*.072,width*h*.46,up*h*.38)
    for i in range(5):
        a=i*pi*.2
        panel(leaf,crown+Y*h*.24,(X*cos(a)+Z*sin(a))*h*.53,Y*h*.46)
    for i in range(5):
        a=i*pi*.2
        panel(leaf,p+Y*.22,(X*cos(a)+Z*sin(a))*1.43,Y*.58)


def promenade():
    for x in (-13,25):
        for z in (40,48,60,102,115,126,142):
            if x==-13 and z==48: continue
            plant(x,z,garden_seed.uniform(6.8,9.2))
    for x in (-5,17):
        for dx,dz in ((-3,-4),(2,-6),(4,3),(-1,6),(-4,3)):
            plant(x+dx,81+dz,garden_seed.uniform(6.9,9.9))
        for dx in (-5,4.7):
            plant(x+dx,136.4,garden_seed.uniform(7.1,9.8))
        for z in (69,94,130,142):
            seat(x,z,-1 if z in (69,130) else 1)
    for x in (2.2,9.8):
        for z in (40.5,61,72,92,102,131,142):
            p=V((x,0,z))
            rod(black,p,p+Y*3.15,.046)
            rod(marine,p,p+Y*.43,.113)
            rod(lamp,p+Y*3.14,p+Y*3.55,.137,8)
            rod(marine,p+Y*3.55,p+Y*3.62,.247,8)
            box(collider,p+Y*1.75,(.127,3.5,.127))
    for z in (38.9,100.1,130):
        for x in (10.4,14.6): box(black,(x,.69,z),(.085,1.38,.093))
        box(collider,(12.5,.74,z),(4.67,1.48,.095))
        signboard((12.5,1.19,z),4.65,0 if z<90 else 1)
        signboard((12.5,1.19,z+.09),4.65,2,1)


leaf=leaf_cards()
beds()
water_square()
pergola()
bandshell()
promenade()
print('Tide Garden triangles',sum(len(pts)-2 for batch in groups.values() for pts,_ in batch)-tri_start)

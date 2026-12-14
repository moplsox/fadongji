"""Portside • East / Promenade 88.

Executed once from generate_arena.py, sharing the library of finishes and the
geometry batcher. +Y is up and the waterfront is north (-Z). All texture art is
generated here. The four east/west footpaths cross the walk at z=0,30,77,122.
"""
# Use a private random stream so changes to this block never alter the park.
from random import Random

east_random = Random(812)
east_before = sum(len(pts)-2 for faces in groups.values() for pts, _ in faces)


def east_branding():
    # Local shops have separate palettes but share fascia dimensions.
    entries = [
        ('11404b', 'f2d38e', '潮  汐', 'ROASTERY    /    08'),
        ('e8cf9f', '543826', '船 坞 面 包', 'MORNING   LOAF'),
        ('b4442d', 'ffecd0', '甲板食堂', 'FRESH    CATCH'),
        ('17384c', '9aead5', '东岸体育社', 'EAST    BAY    S.C.'),
        ('20514c', 'eef5db', '林  间', 'BOTANICALS'),
        ('28353b', 'f6b36a', '灯 塔 书 局', 'LIGHTHOUSE   BOOKS'),
        ('f0b544', '162938', '起跑线', 'RUNNERS    LAB'),
        ('e9e3cc', '812d25', '渡口邮局', 'PORTSIDE    POST'),
        ('1d454e', 'f8d2a1', '滨 海 市 集', 'QUAYSIDE   MARKET'),
        ('4a3542', 'f6dda6', '海 风 酒 店', 'HOTEL   DE   LA  MER'),
        ('c7d3d2', '18444d', '环 湾 中 心', 'BAYLINE   CENTRE'),
        ('c25c40', 'fff7dd', '南 岸 艺 廊', 'HARBOUR   ARTS'),
        ('f6e7c3', '214758', '北 码 头', 'NORTH   WHARF'),
        ('163c4b', 'f7dc84', '海景露台', 'SUNSET   TERRACE'),
        ('f0ebe2', '443a49', '云 海 公 寓', 'RESIDENCE    88'),
        ('236064', 'fff6d9', '东 岸 步 行 街', 'PROMENADE    88'),
    ]
    sheet = Image.new('RGB', (2048, 640))
    art = ImageDraw.Draw(sheet)
    font = str(OUT/'fonts/NotoSansCJK-Regular.ttc')
    zh = ImageFont.truetype(font, 71, index=2)
    en = ImageFont.truetype(font, 26, index=2)
    for k, (a, b, name, tiny) in enumerate(entries):
        x, y = k % 4*512, k//4*160
        a, b = '#'+a, '#'+b
        art.rectangle((x,y,x+511,y+159),fill=a)
        art.rectangle((x+10,y+10,x+501,y+149),outline=b,width=2)
        art.text((x+256,y+53),name,font=zh,anchor='mm',fill=b,stroke_width=1)
        art.text((x+256,y+123),tiny,font=en,anchor='mm',fill=b)
    return mat('East • shop marquees', rough=.51, maps=(image('Promenade shopfronts',sheet),))


def east_glass():
    """A tiled six-storey curtain wall of 12 bays, with blinds, ceiling lights,
    stepped reflections, shadowed spandrels and recessed aluminium frames."""
    r = east_random
    w,h = 1536,1392
    data = np.zeros((h,w,3), dtype=np.float32)
    yy,xx = np.mgrid[:h,:w]
    sky = np.array([123,166,187],np.float32)
    land = np.array([48,83,107],np.float32)
    for col in range(12):
        a = col*128
        for row in range(6):
            y = row*232
            region = data[y:y+232,a:a+128]
            light = r.random()
            base = .45*land+.55*sky if light < .26 else sky if light > .86 else land
            # Each bay catches a fragment of the reflected opposite roofline.
            tint = r.uniform(.74,1.07)
            region[:] = base*tint + np.linspace(18,-12,232)[:,None,None]
            p = r.randrange(15,118)
            roofline = r.randrange(50,225)
            region[roofline:,:p] *= .72
            region[max(28,roofline-52):,p:] *= .8
            if r.random() < .47:
                depth = r.randrange(35,194)
                curtain = np.array([174,172,154] if light>.9 else [134,154,164])
                region[:depth] = region[:depth]*.50 + curtain*.5
                region[:depth:5] *= .79
                region[depth-3:depth] *= .5
            elif r.random()<.65:
                region[34:38,20:108] = [235,220,188] if light>.64 else [149,171,187]
                region[42:46,29:98] = region[34:38,29:98] * .72
            region[:12] = [28,49,61]
            region[-22:] = [45,64,72]
            region[12:26] *= np.linspace(.61,1.,14)[:,None,None]
            region[:,:5] = [40,54,59]
            region[:,5:8] = [172,180,182]
            region[:,-4:] = [35,48,54]
            region[198:201] = [49,69,79]
    data += (5*np.cos(.041*xx-.004*yy)+3*np.cos(.018*xx+.017*yy))[:,:,None]
    return image('East • louvred glazing',data)


fascia = east_branding()
panes = east_glass()
glazing = mat('East • harbour glass',rough=.25,metal=.17,maps=(panes,))
smoke = mat('East • amber glass','d8c5b3',.29,.16,maps=(panes,))
patina = mat('East • oxidised bronze','347266',.46,.26)
clay = mat('East • terracotta','b26d50',.78)
cream = mat('East • travertine','d6b992',.79)
sage = mat('East • clipped foliage','467449',.88)


def marquee(k,p,normal,w,h):
    right = Y.cross(normal)*(w/2)
    up = Y*(h/2)
    a,b = k%4,k//4
    face(fascia, (p-right-up,p+right-up,p+right+up,p-right+up),
         [((a+u)/4,1-(b+v)/4) for u,v in ((.006,.98),(.994,.98),(.994,.02),(.006,.02))])


def flat_size(direction,w,h,d):
    return (w,h,d) if direction.z else (d,h,w)


def building_faces(x,z,w,d):
    for normal in (-X,X,-Z,Z):
        width,depth = (d,w) if normal.x else (w,d)
        yield V((x,0,z))+normal*(depth*.5), normal, width


def terrace_roof(x,z,w,d,top,tint):
    box(stone,(x,top,z),(w+.33,.30,d+.33))
    box(black,(x,top+.16,z),(w-.54,.08,d-.54))
    for base,n,span in building_faces(x,z,w,d):
        box(tint,base+Y*(top+.345),flat_size(n,span+.17,.52,.18))
    # Rooftop plant with grilles, parallel ventilation ducts and a lift head.
    base = V((x-w*.21,top+.24,z+d*.14))
    box(stone,base+Y*1.45,(w*.31,2.9,d*.32))
    box(tint,base+Y*2.92,(w*.31+.3,.17,d*.32+.3))
    for i in range(3):
        a = V((x+w*.21,top+.68,z+i*2.47-d*.23))
        box(galv,a,(3.2,.96,1.7))
        for j in (-.82,.82):
            rod(black,a+X*j+Y*.48,a+X*j+Y*.55,.59,10)
        box(galv,a-X*w*.15,(w*.29,.61,.63))


def tower(x,z,w,d,levels,cladding,style,logo,street_axis):
    """A recessed arcade at pavement level, deep mullions, stepped core."""
    trim = (ivory,black,patina,clay)[style]
    upper = (glazing,smoke,glazing,smoke)[style]
    h = 4.9+3.42*levels
    pedestal = .56
    # Street level, with a recessed plinth, curtain wall and full depth canopy.
    box(black,(x,2.4,z),(w,4.8,d),True)
    box(stone,(x,pedestal/2,z),(w+.18,pedestal,d+.18))
    box(cladding,(x,4.62,z),(w+1.15,.57,d+1.15))
    for p,n,span in building_faces(x,z,w,d):
        rt=Y.cross(n)
        bays = max(3,round(span/4.0))
        stride = span/bays
        panel(smoke,p+n*.012+Y*2.37,rt*span,Y*3.76,span/18,.164)
        if n==street_axis:
            # Upper floors cantilever over a recessed main entrance.
            box(trim,p+n*1.16+Y*3.78,flat_size(n,span*.73,.23,2.56))
            for side in (-1,1):
                box(galv,p+n*2.16+rt*(span*.355*side)+Y*1.87,(.23,3.74,.23),True)
            marquee(logo,p+n*2.46+Y*3.86,n,4.35,1.16)
        for j in range(bays+1):
            q=p + rt*(-.5*span+j*stride)
            box(cladding,q+n*.13+Y*2.34,flat_size(n,.34,4.68,.32))
        # Geometry only for the large shade projections. The atlas handles
        # hundreds of individual panes, blinds and opening lights.
        panel(upper,p+Y*((4.9+h)*.5),rt*span,Y*(h-4.9),span/19.2,levels/6)
        for y in range(0,levels,1 if style!=2 else 2):
            edge = p+n*.13+Y*(4.9+3.42*y)
            box(cladding,edge,flat_size(n,span+.42,.32 if style else .48,.67))
            if style in (0,3):
                box(trim,edge+Y*.29,flat_size(n,span+.28,.095,.48))
        for j in range(bays+1):
            edge = p+rt*(-.5*span+j*stride)
            if j in (0,bays) or style in (1,2):
                box(cladding,edge+n*.16+Y*((4.9+h)*.5),flat_size(n,.41 if j in (0,bays) else .22,h-4.9,.46))
        if style in (0,3) and n in [street_axis,-street_axis]:
            for j in range(0,bays,2):
                pier = p + rt*(-.5*span+(j+.5)*stride)
                box(trim,pier+n*.36+Y*((4.9+h)*.5),flat_size(n,.86,h-4.9,.38))
            for y in range(0,levels):
                # Stacked balconies, real open rails and a projecting slab.
                deck = p+Y*(5.02+3.42*y)+n*.86
                box(cladding,deck,flat_size(n,span-.65,.19,1.48))
                box(black,deck+Y*.94+n*.72,flat_size(n,span-.65,.09,.09))
                panel(trim,deck+Y*.48+n*.715,rt*(span-.65),Y*.52)
                for j in range(bays+1):
                    q=deck+rt*((span-.82)*(j/bays-.5))+n*.72
                    box(trim,q+Y*.48,(.075,.96,.075))
    box(collider,(x,(h+4.8)/2,z),(w,h-4.8,d))
    terrace_roof(x,z,w,d,h,cladding)
    if levels>=8:
        for n in (-X,-Z):
            span = d if n.x else w
            cap = V((x,h-1.65,z))+n*((w if n.x else d)*.5+1.8)
            box(trim,cap-n*.08,flat_size(n,span*.68,2.65,.16))
            marquee(logo,cap+n*.014,n,min(10.,span*.65),2.58)


def cafe_setting(x,z,shade=False):
    c = V((x,0,z))
    rod(black,c,c+Y*.09,.315,8)
    rod(galv,c,c+Y*.72,.069,6)
    rod(wood,c+Y*.7,c+Y*.775,.66,12)
    box(collider,c+Y*.384,(1.14,.768,1.14))
    for s in (-1,1):
        a=c+Z*(s*.887)
        box(wood,a+Y*.46,(.51,.07,.46))
        box(wood,a+Y*.687+Z*(s*.22),(.51,.426,.065))
        for e in (-1,1):
            box(black,a+Y*.225+X*(e*.19),(.046,.45,.39))
        box(collider,a+Y*.422,(.51,.844,.48))
    if shade:
        rod(black,c+Y*.75,c+Y*2.8,.038)
        for step in range(8):
            a,b=step*pi/4,(step+1)*pi/4
            left=c+Y*2.29+V((cos(a)*1.56,0,sin(a)*1.56))
            right=c+Y*2.29+V((cos(b)*1.56,0,sin(b)*1.56))
            top=c+Y*2.81
            finish=ochre if step%2 else ivory
            face(finish,(top,right,left))
            face(finish,(left,right,top))
            face(finish,(left,left-Y*.117,right-Y*.117,right))


def market_hall():
    # All four streets pass through. There are no collision planes at doorways.
    c=V((63,0,-12.5))
    w,d=26.,12.
    box(stone,c+Y*.075,(w,d*.0125,d),True)
    box(wood,c+Y*.165,(w-.24,.034,d-.21))
    for p,n,span in building_faces(c.x,c.z,w,d):
        rt=Y.cross(n)
        bays=3 if n.x else 5
        stride=span/bays
        for j in range(bays+1):
            a=p+rt*((j/bays-.5)*span)
            box(marine,a+Y*2.38,(.26,4.76,.26),True)
            box(cream,a+Y*.46,(.41,.92,.41))
            box(galv,a+Y*3.94,(.45,.17,.45))
        for j in range(bays):
            q=p+rt*((j-(bays-1)*.5)*stride)
            if j in [0,bays-1] and n.z:
                box(clay,q+Y*.758,flat_size(n,stride,1.46,.29),True)
                box(wood,q+Y*1.523,flat_size(n,stride,.133,.39))
            if j==(bays-1)//2:
                marquee(8,q+n*.31+Y*4.02,n,4.7 if n.z else 3.8,1.04)
            elif n.z:
                # Bay awnings sweep down toward the promenade.
                top=q+Y*3.79+n*.19
                lower=q+Y*3.05+n*1.88
                for k in range(9):
                    u=rt*(stride*.976*(k/9-.5))
                    v=u+rt*(stride*.976/9)
                    finish=patina if k%2==0 else line
                    for pts in ((top+u,lower+u,lower+v,top+v),
                                (lower+u,lower+u-Y*.19,lower+v-Y*.19,lower+v)):
                        face(finish,pts)
                        face(finish,list(reversed(pts)))
        box(marine,p+Y*4.15,flat_size(n,span+.31,.69,.44))
        box(wood,p+Y*3.79,flat_size(n,span+.25,.14,.49))
    # Folded standing-seam roof with exposed king-post trusses.
    for sign_z in (-1,1):
        rise=Z*(sign_z*7.1)
        high=c+Y*6.65
        low=c+Y*4.35+rise
        beam(patina,high,low,28.,.19)
        box(black,low,(28.2,.16,.25))
        for j in range(19):
            rib=X*((j-9)*1.54)
            beam(marine,high+rib+Y*.119,low+rib+Y*.119,.06,.085)
        for j in range(6):
            r=X*((j-2.5)*5.2)
            beam(wood,c+r+Y*4.12,low+r,.16,.18)
            beam(wood,high+r-Y*.22,low+r-Y*.22,.2,.2)
            beam(wood,c+r+Y*4.12,(high+low)*.5+r-Y*.22,.16,.16)
            beam(marine,high+r-Y*.18,c+r+Y*4.12,.12,.14)
            light=c+r+Y*3.58+rise*.43
            rod(black,light,light+Y*.63,.017,5)
            rod(lamp,light,light+Y*.17,.2,8)
    for x in (53.1,57.56,68.44,72.9):
        for z in (-15.38,-9.54):
            cafe_setting(x,z)


def shops(x,z,n,count,start):
    """Shopfronts on a podium set back from a continuous column line."""
    w,depth=6.5,9.2
    right=Y.cross(n)
    origin=V((x,0,z))
    width=w*count
    box(stone,origin+Y*3.59-n*depth*.5,flat_size(n,width,7.18,depth),True)
    box(ivory,origin+Y*4.17-n*3.34,flat_size(n,width+.35,.32,12.38))
    box(black,origin+Y*3.96+n*2.79,flat_size(n,width+.48,.164,.181))
    box(wood,origin+Y*7.25-n*4.19,flat_size(n,width+.31,.23,10.92))
    for j in range(count):
        sign_index = (start+j)%8
        q=origin+right*((j-(count-1)*.5)*w)
        finish=(patina,cream,clay,marine)[sign_index%4]
        panel(glazing,q+Y*5.78+n*.023,right*(w-.44),Y*2.37,.33,.153)
        panel(smoke,q+Y*1.78+n*.071,right*(w-.21),Y*2.92,.33,.151)
        box(black,q+Y*.184+n*.11,flat_size(n,w-.41,.37,.22))
        box(finish,q+Y*3.49+n*.17,flat_size(n,w-.16,.83,.32))
        box(wood,q+Y*.97+n*.14,flat_size(n,w-.17,.148,.157))
        box(cream,q+Y*2.77+n*.138,flat_size(n,w-.19,.094,.146))
        # Door jambs, recessed light strip and grip bars.
        for k in (-1.83,-.691,0,.691,1.83):
            box(marine,q+Y*1.606+n*.135+right*k,flat_size(n,.077,3.19,.105))
        for k in (-.145,.145):
            box(cream,q+Y*1.22+n*.215+right*k,flat_size(n,.034,.48,.038))
        box(lamp,q+Y*3.982+n*.80,flat_size(n,2.29,.035,.124))
        # A single covered line of shops. Signs face out from the fascia edge,
        # with an illuminated blade projecting at right angles to the pavement.
        box(finish,q+Y*4.27+n*2.943,flat_size(n,w-.063,1.27,.165))
        marquee(sign_index,q+Y*4.27+n*3.04,n,4.55,1.216)
        bracket=q+Y*3.15+n*1.16+right*(w*.33)
        box(marine,bracket,flat_size(n,.088,.68,1.72))
        for s in (-1,1):
            marquee(sign_index,bracket+right*(s*.062),right*s,1.64,.56)
        box(galv,bracket+Y*.561,(.041,.91,.041))
    for j in range(count+1):
        post=origin+right*(w*(j-count*.5))
        box(marine,post+Y*2+n*2.52,(.183,4,.183),True)
        box(cream,post+Y*.317+n*2.52,(.286,.634,.286))
        box(cream,post+Y*3.57+n*.093,flat_size(n,.22,7.14,.36))
    for side in (-1,1):
        p=origin+right*(side*(width*.5+.018))-n*4.54+Y*4.38
        panel(glazing,p,Y.cross(right*side)*7.68,Y*4.19,.5,.24)
    for j in (-1,1):
        q=origin+right*(width*.235*j)-n*5.44+Y*7.72
        box(galv,q,(2.74,.86,2.3))
        box(black,q+Y*.422,(2.41,.071,1.84))


def planter(x,z,w,d):
    base=V((x,0,z))
    box(stone,base+Y*.23,(w,.46,d),True)
    box(wood,base+Y*.488,(w+.086,.071,d+.086))
    box(sage,base+Y*.604,(w-.285,.31,d-.295))
    for j in range(24):
        u=east_random.uniform(-1,1)*(w*.5-.31)
        v=east_random.uniform(-1,1)*(d*.5-.31)
        p=base+V((u,.69,v))
        col=sage if j%3 else patina
        a=east_random.random()*tau
        for k in range(3):
            a+=2.094
            front=V((cos(a),0,sin(a)))
            side=front.cross(Y)
            end=p+front*.23+Y*east_random.uniform(.21,.64)
            side=side*.128
            leaf=(p,p+Y*.19-side,end,p+Y*.19+side)
            face(col,leaf)
            face(col,list(reversed(leaf)))


def terrace():
    # Stepped roof deck, entirely walkable. North gate faces the high street.
    center=V((88,0,136))
    box(stone,center+Y*.475,(25,.95,11.4),True)
    for j in range(5):
        y=.19*j
        depth=.365*(5-j)
        box(stone,(88,y+.095,130.3-depth*.5),(14,.19,depth),True)
        box(cream,(88,y+.171,130.3-depth),(14,.031,.04))
    # Central passage across the roof terrace.
    for side in (-1,1):
        for ell in (-1,1):
            edge=V((88+side*11.82,.95,136+5.16*ell))
            box(marine,edge+Y*2.32,(.31,4.64,.31),True)
            box(wood,edge+Y*4.72,(.43,.41,11.74))
            box(wood,edge+Y*4.97-X*(side*5.91),(12.16,.44,.39))
        for j in range(12):
            x=88+side*(j+.5)
            box(cream,(x,6.26,136),(.13,.46,11.65))
        for j in range(4):
            x=88+side*(j*2.45+3.06)
            for z in (133,139):
                # Bistro benches with a weatherproof slatted top.
                box(black,(x,1.153,z),(1.82,.412,.472),True)
                for k in range(-1,2):
                    box(wood,(x,1.405,z+.173*k),(2.,.091,.147))
    marquee(11,V((88,5.92,130.55)),-Z,6.2,1.64)
    # Flush return stairs to the south.
    for j in range(5):
        depth=.365*(5-j)
        box(stone,(88,.19*j+.095,141.7+depth*.5),(14,.19,depth),True)


def build_east():
    # Keep a broad, uninterrupted corridor to the sea and the inland terrace.
    floor(harbor_pavers,88,1,13.95,46,.008)
    floor(harbor_pavers,88,90,13.95,109,.008)
    for z,depth in ((1,46),(90,109)):
        for side in (-1,1):
            box(galv,(88+side*6.47,.021,z),(.101,.031,depth))
    market_hall()
    tower(111,-8,24,15,8,cream,0,9,-Z)
    shops(111,6,-Z,4,2)
    tower(66,15,25,11,4,ivory,2,3,-Z)
    shops(95.4,15,-X,2,0)
    tower(119,17,20,10,5,patina,1,10,X)
    # The west block opens to the stadium, the east block to the promenade.
    shops(78,53,X,4,0)
    shops(98,53,-X,4,4)
    tower(55,54,17,26,9,clay,3,14,-X)
    tower(120,53,17,24,12,ivory,2,10,-X)
    tower(61,101,23,27,7,cream,0,14,X)
    tower(115,99,28,25,6,ivory,1,11,-X)
    tower(57,135,19,15,4,patina,1,11,-Z)
    tower(119,136,20,15,5,clay,3,9,-Z)
    terrace()
    for side in (-1,1):
        for z in (-14,10,19,41.27,63.91,89,114):
            planter(88+side*5.08,z,1.68,4.19)
        for z in (46.3,52.64,58.86,97,106):
            cafe_setting(88+side*4.61,z,True)
    # Paired upright gateway pylons mark the crossing from the stadium.
    for z in (-4.31,4.31):
        box(stone,(46,.244,z),(1.12,.488,1.12),True)
        box(marine,(46,2.51,z),(.56,4.25,.88),True)
        for y in (.51,3.67,4.46):
            box(cream,(46,y,z),(.61,.118,.98))
    box(patina,(46,4.47,0),(.54,1.453,10.21))
    for side in (-1,1):
        marquee(15,V((46+side*.285,4.47,0)),X*side,5.42,1.395)


build_east()
print('Promenade 88 • east triangles',
      sum(len(pts)-2 for faces in groups.values() for pts, _ in faces)-east_before)

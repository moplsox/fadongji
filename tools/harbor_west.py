"""Portside freight terminal, in Godot metres. Executed from generate_arena.py."""
# The truck road at x=-65 and all axes at z=0 / 30 / 77 / 109 are kept clear.
# Keep the shared export deterministic when another district changes its RNG.
_rand = random.Random(2319)
_noise = np.random.default_rng(901)
_font = str(OUT/'fonts/NotoSansCJK-Regular.ttc')
_steel = mat('Crane primer','da5636',.50,.13)
_buff = mat('Crane safety amber','e8ac31',.46,.14)
_pane = mat('Freight glass','476a79',.23,.31)
_rubber = mat('Tyre rubber','181e23',.84)
_slate = mat('Weathered spandrel','57646a',.52,.13)
_ceramic = mat('Silo chalk','d2cfc0',.57,.09)


def freight_atlas():
    # ISO container sidewalls, service doors and roof. Raised pressed ribs,
    # accumulated grime on the lower rails and worn lettering share one atlas.
    h,w=1024,1536
    atlas=Image.new('RGB',(w,h))
    d=ImageDraw.Draw(atlas)
    for i,(color,name,mark) in enumerate([
            ('#9c4232','TRANSHARBOR','TBCU'), ('#26526d','MERIDIAN','MDCU'),
            ('#267771','Portside','PSLU'), ('#d5cbb6','PACIFIC / 07','PFCU')]):
        y=i*256
        ink='#e6e2d1' if i!=3 else '#21455b'
        d.rectangle((0,y,w-1,y+255),fill=color)
        d.text((524,y+106),name,font=ImageFont.truetype(_font,87,index=2),
               anchor='mm',fill=ink,stroke_width=2)
        for j in range(3):
            x=92+j*30
            d.polygon([(x,y+153),(x+31,y+70),(x+52,y+70),(x+21,y+153)],fill=ink)
        for x in (997,1085,1265,1395):
            d.text((x,y+38),mark+'  67'+str(7161+i*7),fill=ink,
                   font=ImageFont.truetype(_font,11,index=2))
            d.text((x,y+58),'45G1    28500 KG',fill=ink,font=ImageFont.truetype(_font,10,index=2))
            d.rectangle((x,y+189,x+36,y+208),fill='#d2a238',outline='#152635',width=2)
        for j in [0,1,2,3]:
            q=1241+j*71
            d.rectangle((q-4,y+14,q+5,y+241),fill='#15212b')
            d.rectangle((q-3,y+14,q+2,y+240),fill='#a2afab')
            d.rectangle((q-16,y+158,q+6,y+165),fill='#8e9694')
        d.line((1348,y+4,1348,y+253),fill='#172c31',width=3)
        d.line((2,y+11,w-1,y+11),fill='#2c3635',width=4)
        d.line((2,y+242,w-1,y+242),fill='#182726',width=4)
        for j in range(85):
            q=_rand.randrange(w)
            length=_rand.randint(3,28)
            d.line((q,y+230,q,y+231-length),fill='#844432')
    y,x=np.mgrid[:h,:w]
    row=y%256
    ribs=np.where((x<1198),x%31,np.where(x>1490,(x-1490)%31,row%35))
    front=np.where((row<14)|(row>240),0,np.clip(np.minimum(ribs-6,25-ribs)/5,0,1))
    shade=np.gradient(front,axis=1)*111+np.gradient(front,axis=0)*90
    dirt=_noise.normal(size=(h,w))*4 + _noise.normal(size=(1,w))*2
    shade+=dirt+front*6-10-np.square(row/256)*18
    rust=np.array(atlas)+shade[:,:,None]
    relief=np.stack([-np.gradient(front,axis=1)*3.8,-np.gradient(front,axis=0)*3.8,np.ones_like(front)],axis=-1)
    relief/=np.linalg.norm(relief,axis=-1,keepdims=True)
    return mat('Intermodal pressing',rough=.61,metal=.10,
               maps=(image('Container identity',rust),image('Pressed ribs',(relief+1)*127.5,True)))


def logistics_signs():
    tex=Image.new('RGB',(1024,1024))
    d=ImageDraw.Draw(tex)
    for i,(bg,ink,copy) in enumerate([
        ('#152e3d','#f4eede','海  港  货  站      /      PORTSIDE'),
        ('#15465c','#dbeada','01    仓库       TRANSIT   SHED'),
        ('#db562f','#f5dfca','02     装卸区     FREIGHT'),
        ('#efd7ab','#183348','限高  5.5 米     CLEARANCE'),
        ('#deb339','#20303a','安全载荷    SWL   40 T'),
        ('#255a6b','#e3ece4','值班室     CONTROL'),
        ('#df6235','#fff5e0','07   /   PORTSIDE'),
        ('#263441','#efba45','HAZARD')]):
        y=128*i
        d.rectangle((0,y,1023,y+127),fill=bg)
        if i==7:
            for q in range(-50,1100,128):
                d.polygon([(q,y+127),(q+60,y),(q+124,y),(q+64,y+127)],fill=ink)
        else:
            f=ImageFont.truetype(_font,67,index=2)
            d.text((512,y+58),copy,anchor='mm',font=f,fill=ink,stroke_width=2)
    return mat('Shipping notes',maps=(image('Terminal wayfinding',tex),))


def galvanized_wall():
    n=512
    row,col=np.mgrid[0:n,0:n]
    rib=np.clip(np.minimum(col%32-5,26-col%32)*.25,0,1)
    damage=_noise.normal(size=(n,n))*5+_noise.normal(size=(1,n))*2
    tone=rib*12+np.gradient(rib,axis=1)*90+damage
    tone[(col%64==2)&(row%128<3)]-=70
    return mat('Cold formed cladding',rough=.58,metal=.18,
               maps=texture('Warehouse galvanized sheet',(143,156,155),tone,1.75*rib+damage*.004))


_freight = freight_atlas()
_signs = logistics_signs()
_wall = galvanized_wall()


def placard(label,p,w,h):
    panel(_signs,p,w,h,idx=label)


def container(x,y,z,i):
    # Each per-instance collision is a single closed box. End doors face east.
    c=V((x,y+1.295,z))
    box(collider,c,(12.18,2.59,2.44))
    for a,b,n,span in [(X*12.12,Y*2.55,Z*1.195,(4,1191)),(-X*12.12,Y*2.55,-Z*1.195,(4,1191)),
                       (-Z*2.42,Y*2.55,X*6.045,(1207,1480)),(Z*2.42,Y*2.55,-X*6.045,(1207,1480)),
                       (X*12.12,-Z*2.42,Y*1.28,(300,1130)),(X*12.12,Z*2.42,-Y*1.28,(300,1130))]:
        p=c+n
        l,r=[t/1536 for t in span]
        top,bot=1-(i*256+4)/1024,1-(i*256+252)/1024
        face(_freight,[p-a/2-b/2,p+a/2-b/2,p+a/2+b/2,p-a/2+b/2],
             [(l,bot),(r,bot),(r,top),(l,top)])
    for side in [-1,1]:
        for v in [-1,1]:
            box(_slate,c+Z*side*1.186+Y*v*1.248,(12.145,.09,.065))
            box(_slate,c+X*side*6.034+Z*v*1.16,(.12,2.58,.107))
        for v in [-.89,-.31,.31,.89]:
            box(galv,c+X*6.058*side+Z*v,(.046,2.32,.044))


def barriers(start,end,sep=2.5):
    a,b=V(start),V(end)
    n=max(1,ceil((b-a).length/sep))
    for i in range(n+1):
        pos=a.lerp(b,i/n)
        rod(_buff,pos,pos+Y*1.045,.04,5)
    for v in [.47,1.05]:
        rod(_buff,a+Y*v,b+Y*v,.04,6)
    beam(collider,a+Y*.55,b+Y*.55,.069,1.07)


def crane(x,z,width,lift,paint):
    # Rubber-tyred gantry with trolley, suspension lines and lifting spreader.
    origin=V((x,0,z))
    for d in [-1,1]:
        p=origin+X*width*.5*d
        box(black,p+Y*.70,(1.38,.80,10.48))
        box(paint,p+Y*1.45,(1.14,.68,10.16))
        box(collider,p+Y*.90,(1.5,1.8,10.60))
        placard(7,p+X*.70*d+Y*.7,-d*Z*10.3,Y*.72)
        for t in [-1,1]:
            post=p+Z*t*4.25+Y*1.64
            top=p+Z*t*1.87+Y*lift
            beam(paint,post,top,.93,1.28)
            beam(collider,post,top,.93,1.28)
            box(galv,post+Y*.82-Z*t*.16,(.99,.19,1.32))
            for off in [2.30,3.44,4.6]:
                wheel=p+Z*off*t+Y*.54
                rod(_rubber,wheel-X*.8,wheel+X*.8,.54,10)
                rod(galv,wheel+X*.79*d,wheel+X*.84*d,.291,8)
            beam(paint,p+Y*(lift-4)+Z*t*2.56,top-X*4.3*d,.53,.63)
        beam(paint,p+Y*(lift-4.4)-Z*2.78,p+Y*(lift-4.4)+Z*2.78,.65,.86)
        for side in [-1,1]:
            beam(black,p+Z*3.97*side+Y*2.13,p-Z*2.55*side+Y*(lift-4.54),.166,.17)
        # A maintenance ladder and guard with small landings.
        for s in [-1,1]:
            box(galv,p+X*d*.85+Y*(lift/2)+Z*.38*s,(.055,lift,.055))
        for j in range(int(lift/.35)):
            box(galv,p+X*d*.85+Y*(j*.35+.24),(.045,.044,.735))
        for y in [3.1,7.2,11.3]:
            box(galv,p+Y*y+X*d*.84,(1.6,.1,1.62))
        box(black,p+Y*(lift+1.58),(1.85,.32,5.45))
    for t in [-1,1]:
        span=origin+Y*lift+Z*1.87*t
        w=width+4.4
        box(paint,span,(w,1.49,1.04))
        box(collider,span,(w,1.49,1.04))
        box(_slate,span+Y*.89,(w,.24,1.12))
        box(galv,span-Y*.742,(w,.145,1.095))
        placard(4,span+Z*.53*t+X*t*5,X*t*8.4,Y*1.03)
        placard(6,span+Z*.53*t-X*t*6,X*t*7.3,Y*1.03)
        barriers(span+Z*.48*t+Y*1.01-X*w*.47,span+Z*.48*t+Y*1.01+X*w*.47)
        for i in range(-15,16,3):
            if abs(i)>w/2-1: continue
            box(paint,span+X*i+Z*.541*t,(.088,1.33,.055))
            box(lamp,span+X*i-Y*.88,(.62,.15,.31))
    trolley=origin+Y*(lift+1.51)
    box(_slate,trolley,(8.8,1.19,5.5))
    box(paint,trolley+Y*1.12+X*2.28,(3.21,1.12,2.72))
    # Operator cab fastened under the north-facing beam.
    cab=origin+X*5.22+Y*(lift-2.05)+Z*2.45
    box(_pane,cab,(1.83,2.58,2.13))
    for d in [-1,1]:
        box(ivory,cab+Y*d*1.28,(2.11,.3,2.32))
        for t in [-1,1]:
            box(paint,cab+X*d*.91+Z*t*1.08,(.18,2.55,.155))
    box(paint,cab+Y*(-.89),(2.03,.51,2.33))
    hook=origin+Y*(lift-4.99)
    for side in [-1,1]:
        box(_buff,hook+Z*side*.97,(12.17,.44,.33))
        placard(7,hook+Z*1.145*side,X*side*12,Y*.353)
        for t in [-1,1]:
            rod(black,trolley+X*3*side+Z*t*1.22,hook+X*4.32*side+Z*t*.97,.05,6)
            rod(black,trolley+X*2.65*side+Z*t*1.22,hook+X*3.3*side+Z*t*.97,.04,6)
            box(black,hook+X*5.93*side+Z*t*.97,(.24,.56,.36))
    for h in [-5.9,0,5.9]:
        box(_buff,hook+X*h,(.47,.45,2.14))
    container(x,hook.y-2.85,z,2)


def warehouse(x,z):
    # Through-running gabled transit shed with four open portals and a high bridge.
    o=V((x,0,z))
    box(stone,o,(26,.03,54))
    for d in [-1,1]:
        p=o+Z*d*27
        # Timber-backed sliding door reveals, concrete plinth and profiled sheets.
        for s in [-1,1]:
            pier=p+X*s*9
            box(stone,pier+Y*.62,(8,1.24,.52))
            box(collider,pier+Y*4,(8,8,.52))
            box(_slate,pier+Y*4.61,(8,6.75,.39))
            for side in [-1,1]:
                panel(_wall,pier+Y*4.61+Z*side*.23,X*side*8,Y*6.73,2,1.6)
            box(_steel,p+X*s*5.04+Y*2.76,(.32,5.52,.73))
            placard(7,p+X*s*5.04+Y*1.56+Z*.377*d,Y*2.94,-X*.278*d)
            box(_pane,p+X*s*9.62+Y*4+Z*d*.275,(5.2,1.91,.11))
            for i in [-2,-1,0,1,2]:
                box(black,p+X*(s*9.62+i*1.28)+Y*4+Z*d*.331,(.069,2,.063))
            for h in [3.04,4,4.96]:
                box(ivory,p+X*s*9.62+Y*h+Z*d*.344,(5.28,.066,.066))
        box(black,p+Y*6.75,(10.4,2.5,.5),True)
        box(_steel,p+Y*5.58,(10.7,.18,.685))
        box(marine,p+Y*7.09,(11,1.49,.78))
        placard(1,p+Y*7.09+Z*d*.406,X*10.74*d,Y*1.32)
        placard(3,p+Y*5.97+Z*d*.292,X*4.97*d,Y*.61)
        for s in [-1,1]:
            face(_slate,[p+Y*8-X*13*s,p+Y*8+X*13*s,p+Y*11])
        box(ivory,p+Y*8.05,(26,.18,.59))
        # Open rain canopy and corner protection.
        box(marine,p+Z*d*1.61+Y*5.53,(11.05,.14,2.68),True)
        for s in [-1,1]:
            beam(galv,p+X*s*4.8+Y*6.61,p+X*s*4.8+Y*5.57+Z*2.86*d,.07,.07)
            q=p+X*s*5.53+Z*d*1.05
            rod(_buff,q,q+Y*.9,.15,8)
            box(collider,q+Y*.45,(.27,.89,.27))
            rod(black,q+Y*.54,q+Y*.68,.157,8)
        # Side clerestory windows, wall sheets and truck crossings.
        a=o+X*13*d
        for z0,z1 in [(-27,0),(12,27)]:
            l=z1-z0
            q=a+Z*((z0+z1)*.5)
            box(stone,q+Y*.61,(.48,1.22,l))
            box(_slate,q+Y*3.26,(.26,4.16,l))
            for s in [-1,1]:
                panel(_wall,q+Y*3.26+X*.18*s,-Z*l*s,Y*4.1,l/4,1)
            box(collider,q+Y*2.69,(.42,5.38,l))
        box(_pane,a+Y*6.64,(.21,2.72,54),True)
        for h in [5.37,6.64,7.83]:
            box(marine,a+Y*h,(.38,.1,54))
        for i in range(-26,27,2):
            box(galv,a+Y*6.61+Z*i,(.23,2.54,.066))
        for i in [-27,-21,-15,-9,-3,0,12,15,21,27]:
            q=a+Z*i
            box(marine,q+Y*4.03,(.5,8.06,.28),True)
            box(_buff,q+Y*.74,(.58,1.48,.34))
        # A shallow pitched roof has actual steel I-beams below the overhang.
        for finish,alt,width in [(marine,0,.21),(_slate,.13,.049)]:
            beam(finish,o+Y*(11+alt),o+Y*(7.86+alt)+X*d*13.64,55.5,width)
        beam(collider,o+Y*11,o+Y*7.86+X*d*13.64,55.5,.23)
        for i in range(-27,28,3):
            beam(galv,o+Y*11.16+Z*i,o+Y*8.02+Z*i+X*d*13.64,.062,.068)
        box(galv,o+Y*7.85+X*d*13.66,(.3,.24,55.5))
    for i in range(-27,28,6):
        tr=o+Z*i
        box(marine,tr+Y*7.52,(25.9,.21,.21))
        for side in [-1,1]:
            beam(marine,tr+Y*10.86,tr+Y*7.89+X*12.9*side,.31,.26)
            for j in range(4):
                end=tr+Y*7.61+X*j*3.18*side
                top=tr+Y*(10.81-j*.734)+X*j*3.18*side
                beam(_steel,end,top,.093,.11)
                beam(black,top,end+X*3.18*side,.11,.12)
            fixture=tr+X*6.12*side+Y*7.25
            box(black,fixture,(2.52,.33,.44))
            box(lamp,fixture-Y*.19,(2.41,.055,.36))
    # West access ramp. A single closed sloped deck collider avoids snagging.
    a=o-X*9.4-Z*24
    b=a+Z*18+Y*4.10
    beam(stone,a-Y*.12,b-Y*.12,4.04,.24)
    beam(collider,a-Y*.12,b-Y*.12,4.04,.24)
    for side in [-1,1]:
        barriers(a+X*side*1.98,b+X*side*1.98)
        beam(_buff,a+X*side*1.83+Y*.02,b+X*side*1.83+Y*.02,.13,.016)
    bridge=o+Y*4-Z*4
    box(galv,bridge,(25,.2,4),True)
    for dx in [-11.9,-6.75,6.75,11.9]:
        box(marine,o+X*dx+Y*1.96-Z*4,(.26,3.92,.34),True)
    barriers(bridge-X*12.31+Z*1.92+Y*.11,bridge+X*12.31+Z*1.92+Y*.11)
    barriers(bridge-X*7.24-Z*1.92+Y*.11,bridge+X*12.31-Z*1.92+Y*.11)
    # East-gallery hoist control booth.
    booth=bridge+X*10.57+Y*1.28
    box(_pane,booth,(3.26,2.47,3.29),True)
    box(_steel,booth-Y*.76,(3.41,.88,3.41))
    box(ivory,booth+Y*1.25,(3.41,.16,3.41))
    placard(5,booth-Y*.76-X*1.72,Z*3.18,Y*.52)
    for i in [-1,1]:
        for j in [-1,1]:
            box(galv,booth+Z*i*1.64+X*j*1.64,(.13,2.5,.13))
    # Keep an uninterrupted centre aisle beneath the mezzanine.
    for d in [-1,1]:
        floor(_buff,x+d*4.28,z,.105,53.9,.026)
        for i in [-23,-17,-11,15,21]:
            if d<0 and i<0: continue
            for j in range(_rand.randrange(1,4)):
                c=o+X*d*8.86+Z*i+Y*(.65+j*1.28)
                box(wood,c,(2.61,1.26,2.6),True)
                for s in [-1,1]:
                    box(_slate,c+X*s*.86,(.08,1.275,2.62))
                    box(black,c+Z*s*.86,(2.62,1.275,.08))


def silo(x,z,h,index):
    p=V((x,0,z))
    rod(stone,p,p+Y*.61,5.1,20)
    rod(_ceramic,p+Y*.59,p+Y*h,4.86,24)
    rod(collider,p,p+Y*h,4.87,16)
    for y in [1,h-1.2,h]:
        rod(_steel,p+Y*(y-.14),p+Y*y,4.895,24)
    for k in range(24):
        def node(j):
            return p+Y*h+4.87*(X*cos(tau*j/24)+Z*sin(tau*j/24))
        u,v=node(k),node(k+1)
        face(galv,[v,u,p+Y*(h+1.25)])
        face(collider,[v,u,p+Y*(h+1.25)])
        if k%2==0:
            rod(_buff,u,u+Y*1.14,.047,5)
        rod(_buff,u+Y*1.14,v+Y*1.14,.039,5)
    box(marine,p+X*4.93+Y*h*.55,(.34,1.6,6.66))
    placard(6,p+X*5.11+Y*h*.55,-Z*6.44,Y*.96)
    for d in [-1,1]:
        box(galv,p+X*d*.41+Z*5+Y*h*.5,(.066,h+.75,.066))
    for j in range(int((h+1)*3)):
        box(galv,p+Z*5+Y*j/3,(.81,.055,.065))


def loading(x,z):
    p=V((x,0,z))
    box(stone,p+Y*3.77,(23,7.54,15.7),True)
    box(marine,p+Y*7.71,(23.6,.73,16.1))
    panel(_wall,p+Z*7.88+Y*4.3,X*23,Y*6.2,6,1.68)
    for d in [-1,1]:
        panel(_wall,p+X*d*11.52+Y*4.3,-Z*d*15.7,Y*6.1,4,1.68)
    for i in [-8,-3,2,7]:
        dock=p+X*i-Z*7.87
        box(marine,dock+Y*3.25,(4.53,4.67,.52))
        box(_slate,dock+Y*3.15-Z*.31,(3.71,4.15,.24))
        for j in range(10):
            box(galv,dock+Y*(1.23+.41*j)-Z*.44,(3.65,.035,.043))
        box(black,dock+Y*1.24-Z*.56,(3.69,.42,1.25),True)
        placard(7,dock+Y*1.24-Z*1.195,-X*3.64,Y*.36)
        box(lamp,dock+Y*5.63-Z*.31,(1.35,.21,.22))
        floor(_buff,x+i-2.32,z-13,.103,9,.013)
    placard(2,p+Y*6.61-Z*7.89,-X*9.6,Y*1.23)


def build_terminal():
    # Asphalt freight lanes flush with the promenade and crossing streets.
    for a,b in [(-22,24),(36,145)]:
        floor(terrain_asphalt,-77,(a+b)/2,93,b-a,.002)
    for x in [-106,-65]:
        for a,b in [(-21,23),(37,144)]:
            for d in [-1,1]:
                floor(line,x+d*3.67,(a+b)*.5,.11,b-a,.012)
            for j in range(a+2,b-1,6):
                floor(_buff,x,j,.132,2.65,.012)
    for z in [0,77,109]:
        for d in [-1,1]:
            for a,b in [(-123,-110),(-102,-69),(-61,-31)]:
                floor(line,(a+b)*.5,z+3.53*d,b-a,.111,.013)
    # Keep truck lane clear under suspended freight.
    crane(-85,-10,30,19.4,_steel)
    crane(-46,55,21,14.7,_buff)
    for x,z,h in [
        (-116,-17,3),(-116,-10,2),(-116,8,1),(-116,14,3),
        (-95,-15,2),(-80,-16,2),(-91,11,1),(-78,16,2),
        (-53,-14,3),(-53,-10,1),(-39,-15,2),(-39,-8,1),
        (-54,11,2),(-38,16,2),(-116,49,2),(-116,58,3),
        (-116,70,1),(-116,89,3),(-116,97,2),
        (-46,44,2),(-46,66,2),(-46,90,3),(-46,97,2),
        (-88,118,3),(-88,123,1),(-80,134,2),(-80,140,2)]:
        for j in range(h):
            container(x,j*2.59,z,(_rand.randrange(4)+j)%4)
    warehouse(-85,71)
    silo(-116,117,16,1)
    silo(-116,134,22,2)
    for i in range(3):
        rod((_buff,_slate,galv)[i],(-116+i*.7,11,117),(-116+i*.7,11,134),.24,8)
    loading(-46,136)


build_terminal()

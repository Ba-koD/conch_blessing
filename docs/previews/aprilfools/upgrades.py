"""Three-dimensional props for the newer upgrades. Front = -Y, Z up.

The same mine, hammer and orb assemblies also supply the animated sheets.
Only printing on genuinely flat faces borrows the original coloured markings.
"""
import math
import numpy as np
from PIL import Image
from mesh3d import Part, T, R, S, lathe, move, material
from recipes import Model, MATS
from objects import new, component, ring_band

MATS.update({
    'basalt':material((75,68,86),spec=.24),
    'cast':material((113,109,108),spec=.36,metal=True),
    'strap':material((110,62,35),spec=.2,rough=.72),
    'brass':material((211,142,50),spec=.48,metal=True),
    'tin':material((177,183,198),spec=.5,metal=True),
    'gauntlet':material((100,97,114),spec=.46,metal=True),
    'volt':material((85,175,254),glow=.32,spec=.65),
    'aqua':material((176,228,255),glow=.24,spec=.48),
    'mine':material((109,116,30),spec=.23),
    'spill':material((118,188,44),spec=.38),
    'hazard':material((245,210,28),spec=.23),
    'switch':material((214,30,28),spec=.4),
    'knit':material((46,45,55),spec=.08,rough=.95),
    'rib':material((66,64,74),spec=.08,rough=.98),
    'carton':material((195,55,35),spec=.14),
    'cream':material((235,221,190),spec=.1),
    'leaf':material((48,96,46),spec=.16),
    'scarlet':material((208,30,51),spec=.16),
    'wine':material((127,19,37),spec=.2),
    'blush':material((255,89,106),spec=.16),
})


def spun(profile,mat,seg=32):
    p=Model()
    p.parts=lathe(profile,mat,seg)
    return p


def disk(r,z,h,mat,bevel=.25):
    b=min(bevel,r*.35,h*.33)
    return spun([(0,z),(r-b,z),(r,z+b),(r,z+h-b),(r-b,z+h),(0,z+h)],mat)


def panel_ink(m,path,box,center,size,y):
    """Place the printing only on the front of a solid panel, in planar runs."""
    x0,y0,x1,y1=box
    a=np.asarray(Image.open(path).convert('RGBA'))[y0:y1,x0:x1]
    w,h=size
    groups={}
    for j,row in enumerate(a):
        x=0
        while x<len(row):
            n=x+1
            while n<len(row) and (row[n]==row[x]).all():n+=1
            r,g,b,alpha=map(int,row[x])
            if alpha>100:
                name='dye_%02x%02x%02x'%(r,g,b)
                if name not in MATS:MATS[name]=material((r,g,b),spec=.03,rough=.95)
                l=center[0]+(x/len(row)-.5)*w
                right=center[0]+(n/len(row)-.5)*w
                top=center[1]+(.5-j/len(a))*h
                bottom=top-h/len(a)
                groups.setdefault(name,[]).extend([(l,y,bottom),(right,y,bottom),(right,y,top),(l,y,top)])
            x=n
    for name,v in groups.items():
        f=[(i,i+1,i+2) for i in range(0,len(v),4)]+[(i,i+2,i+3) for i in range(0,len(v),4)]
        m.parts.append(Part(v,f,name,False))


def bolt(m,x,y,z,size,mat='aqua'):
    poly=[(.42,.5),(-.14,.5),(-.48,-.04),(-.08,-.04),(-.33,-.51),(.49,.13),(.13,.13)]
    return m.plate([(x+a*size,z+b*size) for a,b in poly],.19,mat,y,.045)


def hammer(storm=False):
    m=new()
    h=Model().tube([(0,0,-11),(0,0,-9),(0,0,3)],[1.62,1.49,1.4],'darkbrown')
    for i in range(7):
        h.add(disk(1.62,-9+i*1.3,1.07,'strap',.13))
    h.add(disk(1.59,-10.3,1.22,'iron')).add(disk(1.58,-.84,.72,'iron'))
    if not storm:h.ring((0,0,-11.9),1.56,1.69,.69,'strap')
    component(m,'wrapped grip, ferrules and lanyard',h)
    if storm:
        edge=Model().plate([(-3.1,7.5),(-10,11),(-9,6.8),(-9,2.2),(-10,-2),(-3.1,1.1)],1.4,'tin')
        edge.plate([(-2.4,2),(-8,0),(-7.4,4.4),(-8,9),(-2.4,6.9)],2.8,'steel')
        edge.tube([(-7.8,-1.4,3.9),(-2.4,-1.5,4)],.4,'aqua')
        edge.box((.1,0,4.2),(5.7,6.4,9.2),'iron',.9)
        edge.box((4.7,0,4.2),(4.6,5,5),'steel',.6).box((7.8,0,4.2),(2.1,7,7.5),'tin',.65)
        edge.box((.1,-3.25,4.25),(3.7,.5,6.9),'steel',.4)
        bolt(edge,0,-3.6,4.2,3.3)
        component(m,'axe blade, eye and striking poll',edge)
    else:
        head=Model().box((0,0,5.1),(18.6,7.1,10),'cast',1)
        for side in (-1,1):
            head.box((side*9,0,5.1),(2.7,8,10.7),'steel',.45)
            for face in (-1,1):
                head.tube([(side*6.8,3.64*face,1.6),(side*4.8,3.64*face,5),(side*6.8,3.64*face,8.7)],.67,'iron')
        for face in (-1,1):head.ring((0,face*3.6,5.1),2.65,2.65,.67,'iron')
        head.box((0,0,10.1),(4,3.6,.56),'darkbrown')
        component(m,'forged block, striking faces and round seal',head)
    return m


def mjolnir():
    m=hammer()
    m.transform(R('y',-43)@R('z',12))
    m.camera_pitch=14
    return m


def mine(rusted=False, light=True, puddle=True, legs=False):
    m=new()
    case='strap' if rusted else 'mine'
    if puddle:component(m,'elliptical pool',disk(10,-3.6,1.5,'spill',.55).transform(S(1.2,.88,1)))
    component(m,'pressure housing',disk(9,-2,4.7,case,.5))
    # Diagonal safety stripes hug the curved drum, including the rear.
    for j in range(14):
        v=[]
        for k in range(5):
            t=j*math.pi/7+k*.056
            v.extend([(9.04*math.cos(t),9.04*math.sin(t),-1.54),
                      (9.04*math.cos(t+.27),9.04*math.sin(t+.27),2.15)])
        m.parts.append(Part(v,[(i,i+2,i+1) if i%2==0 else (i,i+1,i+2) for i in range(8)],
                            'hide' if rusted else 'hazard',True))
    m.add(disk(5.35,2.6,1,'iron')).add(disk(4.8,3.52,.53,'tin'))
    m.add(disk(3.05,4,2.4,'switch' if light else ('brown' if rusted else 'blade')))
    if light:m.ball((-1.2,-1.5,6.25),(.86,.64,.26),'cream')
    if rusted:m.tube([(-6,-6.9,2.4),(-4.7,-7.8,1.6),(-5.4,-7.4,.3),(-3.2,-8.6,-1)],.32,'darkbrown')
    if legs:
        for x in [-5,5]:m.tube([(x,0,-2),(x*1.5,0,-6)],1,'iron')
    m.camera_pitch=16
    return m


def belt():
    m=new()
    component(m,'continuous leather belt',ring_band(12,9,-2.7,2.7,1,'strap'))
    for z in [-2.7,2.7]:m.ring((0,0,z),11.75,8.8,.35,'darkbrown','xy')
    for direction in [-1,1]:
        for a in [.62,.98,1.34]:
            x=direction*12*math.sin(a);y=-9*math.cos(a)
            m.tube([(x,y,-2),(x,y,2)],.53,'cast')
        for z in [-1.45,1.45]:m.ball((direction*4.8,-8.3,z),(.48,.52,.48),'brass')
    badge=Model().box((0,-9.5,0),(8.9,2.25,8.7),'gold',.67)
    badge.box((0,-10.7,0),(6.6,.28,6.36),'lens',.37)
    bolt(badge,0,-11,0,5.9,'volt')
    component(m,'enamel lightning clasp',badge)
    m.camera_pitch=26
    return m


def gauntlet():
    m=new()
    component(m,'articulated palm',Model().box((0,0,1),(14,5.8,8),'gauntlet',1.6))
    for i,z in enumerate([6,8,8,6.3]):
        x=-5.25+3.5*i
        finger=Model().box((x,0,z-1),(3.25,5.2,5.5),'iron',1)
        finger.box((x,-.75,z+.64),(3.16,4.4,3.8),'gauntlet',.86)
        finger.box((x,-2.5,z-1.65),(3,.8,2.4),'steel',.5)
        finger.box((x,-1.8,z+2.38),(2.64,2.1,.49),'tin',.2)
        component(m,'finger plates',finger)
    m.box((-1,-3.55,.8),(12,2.7,3.55),'gauntlet',1.3)
    m.box((-.7,-4.8,1.75),(9,.4,.66),'tin')
    m.box((0,0,-5),(13.7,6.8,6.45),'gauntlet',.6)
    for s in [-1,1]:m.tube([(s*4,-3.57,-4),(s*2,-3.58,-6),(0,-3.58,-4)],.51,'volt')
    m.box((0,0,-8.6),(15.5,7.9,2),'gold',.55)
    m.camera_pitch=7
    return m


def wave():
    m=new()
    component(m,'spherical source',Model().ball((-7,0,-7),(4.55,4.55,4.55),'volt'))
    for i in range(3):
        a=np.linspace(.37,1.22,19)
        r=8+4.75*i
        pts=[(-7+r*math.cos(t),.35*r*math.sin(2*t)-2,-7+r*math.sin(t)) for t in a]
        m.tube(pts,1.43,'blue')
        m.tube([(x,y-1.05,z) for x,y,z in pts],.91,'aqua')
    return m

def printed(key,path):
    m=new()
    if key=='cereal':
        box=Model().box((0,0,0),(15,8,21),'carton',.5)
        for z in [-10.45,10.45]:
            box.box((0,-1,z),(14.6,5,.32),'carton',.12)
            box.box((0,1.7,z+.11),(14.3,4.3,.23),'blade',.11)
        component(m,'folded breakfast carton',box)
        panel_ink(m,path,(8,9,21,27),(0,-.1),(13.9,19.6),-4.035)
        m.box((0,4.04,.1),(12,.2,14),'cream')
        for z in [5,3,2,1,-1,-3,-4.5]:m.box((0,4.17,z),(8 if z!=5 else 10,.08,.42),'brown',.09)
        for side in [-1,1]:
            m.box((7.5*side,0,3),(.14,4,9),'ivory')
            for z in range(0,7,2):m.box((7.62*side,0,z),(.14,2.7,.4),'brown')
        m.camera_pitch=14
        m.transform(R('z',-27))
    if key=='aging_curve':
        component(m,'walnut frame and inset plot',Model().box((0,0,0),(20,2.3,20),'darkbrown',.45))
        m.box((0,-1.12,0),(18.8,.58,18.8),'cream')
        panel_ink(m,path,(7,6,26,26),(0,0),(18.25,18.25),-1.43)
        m.box((0,1.15,0),(17,.24,17),'wood')
        for x in [-7,7]:m.box((x,1.39,0),(2,.22,1.1),'iron',.09)
        m.tube([(-6,1.45,4),(0,1.68,7.3),(6,1.45,4)],.2,'brass')
    if key=='patch_notes':
        sheet=[(-7.8,11), (3.6,11),(7.8,7),(7.8,-11),(-7.8,-11)]
        m.plate(sheet,.84,'cream',0,.14)
        panel_ink(m,path,(9,9,23,26),(0,-2),(14.3,16.9),-.45)
        m.box((-1.8,-.45,8.5),(10,.14,2),'mane')
        component(m,'turned down page corner',Model().plate([(3.6,11),(7.8,7),(3.6,7)],.49,'ivory',-.65,.1))
        m.tube([(3.55,-.89,10.93),(3.55,-.89,7),(7.72,-.89,7)],.19,'hide')
    if key=='giveaway':
        outline=[(-12,10),(-10,12),(10,12),(12,10),(12,-7),(0,-12),(-12,-7)]
        component(m,'pressed shield and folded rim',Model().plate(outline,1.8,'iron',0,.38))
        m.plate([(x*.95,z*.95) for x,z in outline],.5,'knit',-.91,.14)
        panel_ink(m,path,(5,6,27,23),(0,1.75),(21.7,16.6),-1.20)
        m.box((0,1.12,2),(15,.45,1),'steel')
        for x in [-7,7]:m.ball((x,1.46,2),(1,.8,1),'cast')
    return m


def bottle():
    m=new()
    body=spun([(0,-11),(5.4,-11),(6,-10),(6,4.8),(5.4,5.6),(4.7,6.5),(4.7,7),(0,7)],'cream')
    component(m,'milk bottle with a rolled heel',body)
    m.add(disk(6.9,5,3.2,'blue')).add(disk(6.94,7.4,.6,'volt'))
    m.add(spun([(0,8),(4,8),(3.7,8.8),(2.2,10),(1.7,12.7),(1.1,13.4),(0,13.5)],'muzzle'))
    m.tube([(-3.8,-4.64,-8),(-3.8,-4.64,3.7)],.48,'white')
    m.plate([(-2.1,1),(-1.15,1.6),(0,.5),(1.2,1.6),(2.3,.6),(2.3,-.5),(0,-3.4),(-2.1,-.5)],.55,'ink_pink',-5.95)
    for z in range(-8,4,2):m.box((3.85,-4.55,z),(1.15,.42,.42),'mane')
    m.camera_pitch=6
    return m


def scales():
    m=new()
    m.add(disk(4.5,-11,1.4,'gold')).add(disk(2.8,-9.6,1.35,'gold'))
    m.tube([(0,0,-9),(0,0,8)],.88,'gold')
    m.add(Model().box((0,0,5.5),(20,2,1.6),'gold',.37).transform(R('y',5)))
    m.ball((0,-.25,5.45),(2.15,1.64,2.1),'gold').ball((0,-1.8,5.45),(.9,.46,.95),'light')
    m.add(spun([(0,6.6),(1.4,7.3),(.24,10),(0,10.4)],'brass'))
    m.tube([(7*math.cos(a),.5,4.6+7*math.sin(a)) for a in np.linspace(.23,2.91,24)],.54,'light')
    for s in [-1,1]:
        x,z=8.4*s,-1.8-s*1.2
        for a in [0,2.09,4.19]:
            m.tube([(x,0,5.5-s*.74),(x+3.8*math.cos(a),3.8*math.sin(a),z)],.19,'brass')
        pan=spun([(.01,-2),(2.4,-1.65),(4,0),(3.55,.25),(2,-1),(.01,-1.37)],'gold')
        component(m,'suspended weighing pan',pan,T(x,0,z))
        for j in range(3):m.add(disk(2.5,z+j*.66,.6,'amber').transform(T(x,0,0)))
    m.camera_pitch=9
    return m


def mask():
    m=new()
    profile=[(.1,-9),(7.4,-9),(8,-7.5),(7.8,5),(7.4,8),(5.4,10),(3.4,11),(0,11.3)]
    component(m,'knitted hood',spun(profile,'knit').transform(S(1,.85,1)))
    for a in np.linspace(0,2*math.pi,22,endpoint=False):
        m.tube([(r*math.cos(a),.85*r*math.sin(a),z) for r,z in profile[2:-1]],.3,'rib')
    m.add(disk(9.1,-11,3.5,'rib').transform(S(1,.85,1)))
    for s in [-1,1]:
        eye=Model().box((0,-6.76,2),(6.6,1.05,4.7),'black',.68)
        eye.box((0,-7.3,2),(5.3,.45,2.7),'skin')
        eye.box((-.28*s,-7.55,2),(.91,.24,1.63),'pupil')
        m.add(eye,R('z',s*31))
    m.box((0,-6.81,-3.9),(7,1.13,3.4),'black',.66)
    m.box((0,-7.42,-3.9),(5,.24,1.73),'skin')
    m.box((0,-7.6,-4.2),(3.21,.21,.69),'darkbrown')
    return m


def medal():
    m=new()
    coin=Model().add(disk(7,-1,2,'brass').transform(R('x',90)))
    coin.ring((0,-1,0),6.55,6.55,.52,'hide')
    coin.ring((0,1,0),5.9,5.9,.28,'gold')
    bone=Model().tube([(-3,-1.35,0),(3,-1.35,0)],.71,'ivory')
    for s in [-1,1]:
        for z in [-.9,.9]:bone.ball((s*3.2,-1.33,z),(1.18,.65,1.21),'white')
    coin.add(bone,R('y',-46))
    component(m,'bronze medal and raised bone',coin,T(0,0,-3.8))
    m.ring((0,0,3.93),1.27,1.38,.48,'brass')
    for s in [-1,1]:
        m.plate([(s*.05,4.02),(s*5.3,8.5),(s*5.3,12),(-s*.45,12)],.72,'switch' if s<0 else 'blade',s*.12)
        m.tube([(s*1.4,-.44,5.69),(s*2.4,-.44,11.9)],.24,'red')
    return m


def rose():
    m=new()
    m.tube([(-4,0,-13),(-1.5,0,-9),(0,0,-4),(-.4,0,1),(0,0,5)],[.53,.81,.68,.89,.81],'leaf')
    for side,z in [(1,-6),(-1,-3)]:
        m.tube([(0,0,z),(side*6,0,z+2.8)],.32,'leaf')
        m.add(Model().ball((0,0,0),(3.9,1.01,1.43),'leaf').transform(T(side*5.4,0,z+2.26)@R('y',-side*23)))
    # The flower head is a cup of overlapping petals, tilted towards the viewer.
    flower=Model().ball((0,0,.4),(4,4,1.7),'wine')
    for n,r,h,offset in [(7,6,1,0),(6,4,2,.5),(4,2.14,3,.9),(3,1,4,1.2)]:
        for j in range(n):
            a=360*j/n+offset*60
            petal=Model().ball((0,0,0),(r*.52+1,.95,2.74),'scarlet' if j%3 else 'wine',16)
            petal.tube([(-r*.38,0,2.22),(0,0,2.7),(r*.38,0,2.22)],.24,'blush')
            flower.add(petal,R('z',a)@T(0,-r,h)@R('x',22)@R('y',-14))
    component(m,'whorls of petals',flower,T(0,0,5.2)@R('x',40))
    return m


def build(key,path):
    if key in ('cereal','patch_notes','aging_curve','giveaway'):return printed(key,path)
    return {
        'mjolnir':mjolnir,'megingjord':belt,'jarngreipr':gauntlet,
        'landmine':mine,'wave':wave,'infant_regression':bottle,'jobs_blessing':scales,
        'rainmakers_rose':rose,'plunder':mask,'underdog':medal,
    }[key]()

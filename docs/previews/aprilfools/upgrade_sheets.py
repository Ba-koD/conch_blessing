"""Native-layout mesh renders for equipment, costumes, pickups and UI props.

Keep source animation crops and sockets. The non-object cells (lightning,
glows, sparkle, text and controls) stay in place on mixed sheets.
"""
import hashlib
import json
import math
import numpy as np
from PIL import Image

from actors import native
from build import ROOT, OUT, clean
from mesh3d import R, S, T, move, export_glb, material
from recipes import Model, MATS
from upgrades import bolt, disk, hammer, mine, spun

MATS.update({
    'beard':material((206,96,33),rough=.8), 'fox':material((251,153,67)),
    'rope':material((174,119,51),rough=.9), 'straw':material((231,185,99)),
    'milk':material((251,246,236)), 'ice':material((235,249,255),glow=.38),
    'blueRim':material((87,130,242),glow=.15), 'slate':material((49,43,64)),
    'chest':material((248,176,23),metal=True), 'china':material((226,209,186)),
})


class Sheet:
    def __init__(self,path):
        self.path=ROOT/'resources/gfx'/(path+'.png')
        self.src=Image.open(self.path).convert('RGBA')
        self.out=self.src.copy()
        self.parts=[]

    def pose(self,rect,model,matrix=None,export=True):
        x,y,w,h=rect
        clip=(x,y,x+w,y+h)
        src=self.src.crop(clip)
        l,t,r,b=src.getbbox()
        if matrix is None:
            # Fit each assembly in its own authored frame, including squash
            # on landing, without shifting the surrounding animation layers.
            pts=np.vstack([p.v for p in model.parts])
            mid=(pts.min(0)+pts.max(0))/2
            sx,sz=np.array([r-l,b-t])/np.ptp(pts[:,[0,2]],axis=0)
            matrix=T((r+l)/2,0,-(b+t)/2)@S(sx,min(sx,sz),sz)@T(*-mid)
        posed=Model().add(model,matrix)
        image=native(posed,w,h,0,0)
        # Remove only the faint resampling fringe outside the crop.
        self.out.paste((0,0,0,0),clip)
        self.out.paste(image.crop((l,t,r,b)),(x+l,y+t))
        if export:self.parts.extend(move(posed.parts,T(x,0,-y)))

    def save(self):
        path=self.path.with_stem(self.path.stem+'_af3d')
        self.out.save(path)
        export_glb(clean(self.parts),MATS,OUT/'models'/f'{self.path.stem}.glb')
        print(self.path.stem,flush=True)
        return dict(source=self.path.relative_to(ROOT/'resources').as_posix(),
                    still=path.relative_to(ROOT/'resources').as_posix(),
                    sourceSha256=hashlib.sha256(self.path.read_bytes()).hexdigest())


# Mjolnir's RING offsets are per 32px cell. In particular the clockwise axe
# uses a different diagonal translation. Rotate about the pommel, never about
# a silhouette centre. The second half of each sheet is the original whoosh.
SOCKETS={
    'club':[(4.4,16),(26.6,16),(5.5,5.5),(25.5,25.5),(16,4.4),(16,26.6),(25.5,5.5),(5.5,25.5)],
    'storm':[(3.2,15.5),(27.8,16.5),(4.01,5.31),(26.99,26.69),(16.5,3.2),(15.5,27.8),(26.69,4.01),(5.31,26.99)],
    'storm_cw':[(3.2,15.5),(27.8,16.5),(6.01,3.31),(25.99,28.69),(16.5,3.2),(15.5,27.8),(28.69,6.01),(3.31,25.99)]
}


def weapon_sheets():
    for key,sockets in SOCKETS.items():
        sheet=Sheet('effects/conch_mjolnir_'+key)
        axe=key!='club'
        weapon=hammer(axe)
        if key=='storm_cw':weapon.transform(S(-1,1,1))
        if axe:weapon.ball((0,0,-10.6),(1.9,1.9,1.95),'strap')
        grip=T(z=10.6 if axe else 11.9)
        for i,((x,y),a) in enumerate(zip(sockets,[90,-90,135,-45,180,0,-135,45])):
            pose=T(x,0,-y)@R('y',a)@S(1.19,1,1.07 if axe else 1.06)@grip
            sheet.pose((32*(i%2),32*(i//2),32,32),weapon,pose,i==0)
        yield sheet.save()
    sheet=Sheet('effects/conch_mjolnir_storm_planted')
    weapon=hammer(True)
    weapon.ball((0,0,-10.6),(1.9,1.9,1.95),'strap')
    # ANM2 pivot (12.5,32), Thor.planted.head and Thor.planted.pommel.
    angle=math.degrees(math.atan2(-16.47,-7.47))
    sheet.pose((0,0,32,32),weapon,T(12,0,-17)@R('y',angle)@S(1.30,1,1.22)@T(z=-4.2))
    yield sheet.save()
    sheet=Sheet('effects/conch_mjolnir_strap')
    for i,sway in enumerate([0,0,-5,-2,2,5]):
        band=Model()
        for side in (-1,1):
            band.tube([(side*.5,0,0),(side+.28*sway,0,-4),(side*.8+sway,0,-9),(sway,0,-10)],
                      .83,'strap' if side<0 else 'darkbrown')
        band.box((0,0,-.8),(3.3,2,2),'strap')
        sheet.pose((24*i,0,24,24),band)
    yield sheet.save()
    sheet=Sheet('effects/conch_mjolnir_orb_tears')
    sphere=Model().ball((0,0,0),(6,6,6),'blueRim')
    sphere.ball((-.25,-2,.25),(5.43,4.56,5.43),'volt')
    sphere.ball((-.7,-3.87,.7),(4.25,3.31,4.25),'ice')
    for row in range(4):
        for i in range(8 if row%2==0 else 5):
            sheet.pose((32*i,32*row,32,32),sphere,export=row==1 and i==4)
    yield sheet.save()


def mines():
    sheet=Sheet('effects/conch_landmine')
    for i in range(14):
        phase=i%7
        m=mine(i>=7,i<7 and phase in (0,4),i<7 and phase in (1,2,3,4),phase>=5)
        m.transform(R('x',18))
        if phase>=5:m.transform(R('y',5 if phase==5 else -5))
        sheet.pose((i*17,0,17,11),m)
    return sheet.save()


def costumes():
    sheet=Sheet('characters/conch_thor_head')
    for i in range(4):
        side,blink=i>=2,i%2
        beard=Model()
        for j in range(-3,4):
            tip=17-abs(j)*3
            beard.tube([(j*3,0,0),(j*3.3,-1,-4),(j*2.5,-1.4,-tip*.68),(j*1.62,0,-tip)],
                       [2.3,2.3,1.55,.37],'beard' if j%2==0 else 'fox')
        beard.tube([(0,-.8,-13),(0,-.6,-15)],1.82,'brass')
        if side:beard.transform(R('z',41))
        sheet.pose((32*i,19,32,17),beard)
        # Preserve the exposed skin between the eyes. Fit lids separately
        # because the blink occupies only the bottom of each eye socket.
        for l,w in ([(16,7)] if side else [(6,7),(20,7)]):
            eye=Model().ball((0,0,0),(4,2,4),'volt')
            eye.ball((-.4,-1.54,.5),(2.8,1.4,2.66),'ice')
            top=15 if blink else 10
            sheet.pose((32*i+l,top,w,19-top),eye)
    yield sheet.save()
    sheet=Sheet('characters/conch_thor_body')
    def cape(lean):
        m=Model()
        for n in range(-4,5):
            m.tube([(n*1.65,0,1),(n*2,-1,-6),(n*2.35+lean,-.5,-12)],
                   [1.35,1.64,1.65],'wine' if n%2 else 'scarlet')
        return m
    for i in range(10):
        m=cape(1.3*math.sin(i*math.pi/5))
        for s in (-1,1):
            m.ball((s*7,-1,-.55),(3.5,2.5,2.63),'steel')
            m.ball((s*7,-2,-.16),(3.35,2.12,2.12),'tin')
        sheet.pose((32*i,0,32,32),m,export=i==0)
    pads=Model().ball((0,0,0),(3,2,2),'tin')
    for l,r in [(0,11),(11,21),(21,32),(32,50),(50,56)]:
        sheet.pose((l,32,r-l,32),pads)
    sheet.pose((0,64,32,40),cape(0))
    sheet.pose((32,64,32,40),cape(-10).transform(R('z',52)))
    yield sheet.save()

def wards():
    sheet=Sheet('effects/conch_jangseung_rope')
    for i,start in enumerate((0,73)):
        for side in (0,1):
            m=Model()
            def point(u,y=0,z=0):
                return (u,y,z-4.5*math.sin(u*math.pi/61))
            for j,mat in enumerate(('rope','scarlet' if i else 'straw')):
                m.tube([point(x,math.cos(.89*x+j*math.pi),math.sin(.89*x+j*math.pi)) for x in range(62)],1.13,mat)
            for x in (13,46):
                m.tube([point(x,-1),point(x+1,-2,-4),point(x+.5,-2,-6)],[.43,.9,.7],'wine')
                m.ball(point(x,-.8), (1.42,1.8,1.8),'straw')
            if side:m.transform(R('y',90))
            sheet.pose((start+62,0,11,56) if side else (start,0,62,12),m)
    yield sheet.save()
    sheet=Sheet('effects/conch_plunder_lock')
    lock=Model().box((0,0,-1),(10,4,7.4),'chest',.8)
    lock.tube([(-3,0,2),(-3,0,5),(-2,0,6),(2,0,6),(3,0,5),(3,0,2)],.9,'brass')
    lock.ball((0,-2,0),(1.42,.41,1.36),'slate').box((0,-2,-1.6),(1.5,.5,2),'slate')
    sheet.pose((0,0,11,13),lock)
    # Break the one rendered shackle exactly at the authored split.
    sheet.out.paste(sheet.out.crop((0,0,6,13)),(12,0))
    sheet.out.paste(sheet.out.crop((6,0,11,13)),(19,0))
    yield sheet.save()
    sheet=Sheet('items/pick ups/pickup_gebo')
    stone=Model().ball((0,0,0),(7.6,4,11.7),'slate',9)
    for s in (-1,1):
        stone.tube([(s*x,-4*math.sqrt(1-(x/7.6)**2-(z/11.7)**2),z)
                    for z in range(-6,7) for x in [z*.57]],.87,'chest')
    for x in (0,64):sheet.pose((x,0,32,32),stone,export=x==0)
    yield sheet.save()
    sheet=Sheet('ui/conch_thor_set')
    sheet.pose((0,0,16,16),bolt(Model(),0,0,0,14).transform(R('z',-12)))
    yield sheet.save()


# Rounded cereal pieces with actual holes. The pickup and HUD share meshes.
DIGITS=[
    [[(0,0),(0,6),(4,6),(4,0),(0,0)]],
    [[(0,4.7),(2,6),(2,0)],[(0,0),(4,0)]],
    [[(0,5),(1,6),(4,6),(4,4),(0,1),(0,0),(4,0)]],
    [[(0,6),(4,6),(4,0),(0,0)],[(1,3),(4,3)]],
    [[(0,6),(0,3),(4,3)],[(4,6),(4,0)]],
    [[(4,6),(0,6),(0,3),(4,3),(4,0),(0,0)]],
    [[(4,6),(0,6),(0,0),(4,0),(4,3),(0,3)]],
    [[(0,6),(4,6),(1,0)]],
    [[(0,0),(0,6),(4,6),(4,0),(0,0)],[(0,3),(4,3)]],
    [[(4,3),(0,3),(0,6),(4,6),(4,0),(0,0)]],
]
FROSTING=[(235,198,152),(241,79,53),(255,137,42),(253,210,49),(131,197,69),
          (67,188,159),(119,150,234),(190,123,214),(249,118,149),(159,95,48)]


def cereal():
    pickup=Sheet('items/pick ups/pickup_conch_cereal')
    hud=Sheet('ui/conch_cereal_ui')
    for i,paths in enumerate(DIGITS):
        mat=f'icing{i}'
        MATS[mat]=material(FROSTING[i],spec=.22)
        m=Model()
        for path in paths:
            loop=path[0]==path[-1]
            points=[(x,0,z) for x,z in (path[:-1] if loop else path)]
            m.tube(points,1.01,mat,loop)
            for p in points:m.ball(p,(1.04,1,1.02),mat,10)
        pickup.pose((i*16,0,16,16),m)
        hud.pose((i*10,30,10,12),m)
    yield pickup.save()
    # Back, front and milk are layered separately around the flying digits.
    back=spun([(0,0),(15,1),(24,5),(26,6),(26,7),(24,7),(15,3),(0,2)],'china')
    hud.pose((0,0,56,28),back.transform(R('x',14)))
    bowl=spun([(0,0),(11,0),(12,2),(22,8),(26,13),(26,15),(24,15),(21,10),(11,3),(0,3)],'china')
    bowl.ring((0,0,12.3),25.65,25.65,.72,'blueRim','xy')
    # Only the near wall may cover pieces that have fallen into the bowl.
    for p in bowl.parts:p.f=p.f[p.v[p.f,1].mean(axis=1)<=0]
    hud.pose((56,0,56,28),bowl.transform(R('x',9)))
    hud.pose((100,28,56,28),disk(22,0,1,'milk').transform(R('x',10)))
    hud.pose((112,0,9,9),Model().ring((0,0,0),3,3,1.54,'brass'))
    carton=Model().box((0,0,0),(7,4,7.5),'milk').box((0,0,4.35),(5,2,1.84),'china')
    carton.box((0,-2.1,.7),(7,.2,2.35),'blueRim')
    hud.pose((122,0,8,10),carton.transform(R('z',12)))
    yield hud.save()


def rows():
    return [*weapon_sheets(),mines(),*costumes(),*wards(),*cereal()]


if __name__=='__main__':
    path=OUT/'extras.json'
    current=json.loads(path.read_text(encoding='utf-8'))
    additions=rows()
    replaced={r['source'] for r in additions}
    combined=[r for r in current if r['source'] not in replaced]+additions
    path.write_text(json.dumps(combined,indent=2)+'\n',encoding='utf-8')

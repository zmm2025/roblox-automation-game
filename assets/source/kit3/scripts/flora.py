from mesh import *
from stone import rock
from math import pi

SUN=['#FF8C00','#FFC532','#FFD64E','#DA7610','#FFAF20','#FFE47B']
SUN_TOP=['#FFF0A3','#FFF8D5','#FFE269','#FFC649','#FFF09D','#FFE778']
BLUE=['#1F9CFF','#42E8FF','#8AF9FF','#1685E1']
ROSE=['#FF2F86','#FF77D5','#FFB2F0','#C039BC']
VIOLET=[['#512D87','#6A3FB0'],['#8156C2','#9355D8','#7548B1'],['#A780E3','#986DE0']]
COBALT=[['#313CA2','#354CC0'],['#3F5CE0','#536DD8','#4354BA'],['#819AFF','#5C80FF']]

def sun(a,x,y,z,h,r,dx,dy,phase):
    n=6 if phase==.14 else 5
    rows=[ring(n,r*.55,z,x,y,angle=phase),
          ring(n,r,z+h*.64,x+dx*.68,y+dy*.68,angle=phase),
          ring(n,r*.77,z+h*.83,x+dx*.89,y+dy*.89,angle=phase+.11),
          ring(n,r*.27,z+h,x+dx,y+dy,angle=phase+.23)]
    a.loft('Glow',rows,[SUN,SUN_TOP,SUN_TOP[2:]+SUN_TOP[:2]],cap='#FFF2B7',bottom=False)

def sunstones(i):
    h=(4,8,16)[i]
    a=Model('sunstone_cluster_'+'sml'[i],(120,200,320)[i],'#FFFFFF')
    rock(a,'Body',0,0,0,h*1.04,h*.18,6+i,71+i,VIOLET,depth=.83)
    stones=[(-.06,.09,.08,.92,.222,-.03,.02,.14),(-.2,0,.08,.55,.145,-.27,-.04,.4),
            (.19,-.01,.07,.63,.153,.23,.05,-.16),(.015,-.17,.08,.35,.132,-.04,-.12,.26),
            (-.17,.15,.10,.63,.122,-.17,.17,.68),(.19,.14,.1,.43,.13,.19,.16,.35),
            (.28,-.13,.07,.23,.085,.14,-.05,.28)]
    for x,y,z,ht,r,dx,dy,p in stones[:(2,4,7)[i]]:
        sun(a,x*h,y*h,z*h,ht*h,r*h,dx*h,dy*h,p)
    if i==0:
        a.loft('Glow',[ring(3,.25,.30,.66,-.26),ring(3,.43,1.0,.90,-.38),[(1.10,-.40,1.38)]],
               [SUN,SUN_TOP],bottom=False)
    return a

def blade(a,x,y,z,h,w,dx,dy,phase,palette):
    # A broad bevel and a slanted chisel cut give each prism a long blade silhouette.
    def section(t,r,slant):
        pts=ring(4,w*r,z+h*t,x+t*dx,y+t*dy,.60,phase)
        return [(xx,yy,zz+slant*h*s) for (xx,yy,zz),s in zip(pts,(1,.26,-1,-.26))]
    rows=[section(0,.67,0),section(.68,1,.045),section(.86,.75,.075),
          [(x+dx+.43*w*cos(phase),y+dy+.43*w*sin(phase),z+h)]]
    a.loft('Glow',rows,[palette,palette[1:]+palette[:1],[palette[2],palette[1],palette[2],palette[0]]])

def prisms(i):
    h=(5,10,20)[i]
    a=Model('prism_spire_'+'sml'[i],(120,200,320)[i],'#FFFFFF')
    rock(a,'Body',0,0,0,h*.60,h*.134,6+i,47+i,COBALT,depth=.85)
    blades=[(-.04,.05,.95,.108,.06,.012,.4,BLUE),(.12,-.025,.59,.082,.13,.033,-.3,ROSE),
            (-.14,-.015,.50,.073,-.15,-.04,.71,BLUE),(.03,-.12,.35,.078,-.06,-.06,.36,ROSE),
            (.02,.14,.70,.073,-.08,.09,.97,ROSE),(.22,.045,.31,.071,.13,0,.41,BLUE),
            (-.20,.05,.28,.062,-.13,.03,.6,ROSE)]
    for x,y,ht,w,dx,dy,rot,col in blades[:(3,5,7)[i]]:
        blade(a,x*h,y*h,.05*h,ht*h,w*h,dx*h,dy*h,rot,col)
    return a

def arch():
    a=Model('prism_arch',300,'#FFFFFF')
    for side,col in ((-1,BLUE),(1,ROSE)):
        x=side*6.29
        rock(a,'Body',x,.04,0,3.35,2.18,7,35+side,COBALT,depth=1.08)
        def section(cx,z,r):
            return ring(5,r,z,cx,0,aspect=.85,angle=.26)
        # The knees stay outside the walking clearance until above head height.
        a.loft('Glow',[section(x,.58,1.34),section(side*5.85,9.55,1.43),
                section(side*5.06,11.73,1.07),section(side*2.58,14.25,1.11),
                [(side*-.65,.02,16.18+(side+1)*.13)]],
            [col,col[1:]+col[:1],col,col[2:]+col[:2]])
        blade(a,x+side*.39,-.52,.63,6.8,.62,side*.66,.12,.62,ROSE if side<0 else BLUE)
        blade(a,x-side*.38,-.86,.77,4.4,.56,-side*.48,-.36,.27,col)
    a.loft('Glow',[ring(5,0,14.30,y=-.18),ring(5,1.02,15.66,y=-.18,angle=.12),
                   ring(5,.77,16.14,y=-.18,angle=.12),ring(5,0,16.92,y=-.18)],
           [['#B85EFF','#A09AFF','#FF9DE5'],['#E0AEFF','#CA8CFF'],['#FFE6FF','#CABFFF']])
    return a

def spot(a,quad,color,pale):
    # Split the original cap face around an inlaid spot. No decal or coplanar overlay.
    p,q,r,s=map(Vector,quad)
    def at(u,v):
        return tuple((1-v)*p.lerp(q,u)+v*s.lerp(r,u))
    inner=[at(u,v) for u,v in ((.39,.12),(.70,.20),(.81,.50),(.64,.79),(.34,.80),(.19,.48))]
    a.face('Body',inner,pale)
    for face in ([p,q,inner[1],inner[0]],[q,r,inner[2],inner[1]],[r,inner[3],inner[2]],
                 [r,s,inner[4],inner[3]],[s,p,inner[5],inner[4]],[p,inner[0],inner[5]]):
        a.face('Body',face,color)

def mushroom(a,x,y,h,n,spots,small=False,seed=0):
    capx,capy=x+.048*h,y+.017*h
    mints=['#ACEDD2','#D8FFF0','#C2F9DB','#98DBCE']
    a.loft('Body',[ring(6,h*.17,0,x,y,aspect=.89,angle=.3),ring(6,h*.199,h*.14,x-.018*h,y,angle=.3),
            ring(6,h*.121,h*.48,x+.026*h,y,angle=.45),ring(6,h*.142,h*.635,capx,capy,angle=.5)],
            [mints,mints[1:]+mints[:1],mints],top=False)
    phase=.17+seed
    def brim(fraction,radius):
        pts=[]
        for i in range(n):
            t=tau*i/n+phase
            rr=radius*h*(1+.053*cos(3*t+.16))
            pts.append((capx+rr*cos(t),capy+rr*.89*sin(t),h*(fraction+.032*cos(t-.8)+.014*sin(3*t+.6))))
        return pts
    rim=brim(.645,.50)
    lip=brim(.695,.505)
    shoulder=brim(.855,.367)
    top=ring(n,h*.165,h*.967,capx+.008*h,capy-.014*h,aspect=.94,angle=phase)
    pole=(capx+.006*h,capy-.014*h,h)
    gill=ring(n,h*.115,h*.575,capx,capy,angle=phase)
    rim=[(xx,yy,zz+h*(.011 if i%2 else -.012)) for i,(xx,yy,zz) in enumerate(rim)]
    shades=['#FF58A4','#EF389A','#FF67A7','#E83292']
    for i in range(n):
        j=(i+1)%n
        a.face('Glow',[gill[i],gill[j],rim[j],rim[i]],['#B6FFDC','#66F7B1','#91FFCD'][i%3])
        a.face('Glow',[rim[i],rim[j],lip[j],lip[i]],['#C4FFE0','#7DFBC0','#A2FFCE'][i%3])
        for row,(lower,upper) in enumerate(((lip,shoulder),(shoulder,top))):
            quad=[lower[i],lower[j],upper[j],upper[i]]
            paint=vary(shades,i+row)
            if (i,row) in spots:
                spot(a,quad,paint,'#FFE0CB' if i%2 else '#FFCAD6')
            else:
                a.face('Body',quad,paint)
        a.face('Body',[top[i],top[j],pole],vary(shades,i+2))


def glowcap(i):
    h=(4,9,18)[i]
    a=Model('glowcap_'+'sml'[i],(140,220,340)[i],'#FFFFFF')
    n=(7,10,10)[i]
    spots={(k,1 if k%2 else 0) for k in ((0,3,5) if i==0 else (0,2,3,5,7,8)) if k<n}
    mushroom(a,0,0,h,n,spots)
    if i==2:
        for x,y,size in ((-.31,-.14,.31),(.33,-.11,.41)):
            hh=h*size
            xx,yy=x*h,y*h
            a.loft('Body',[ring(5,hh*.18,0,xx,yy),ring(5,hh*.13,hh*.61,xx+.03*hh,yy)],
                   [['#B3F3D8','#D8FFF0']],top=False)
            brim=ring(7,hh*.50,hh*.64,xx+.035*hh,yy,aspect=.90)
            neck=ring(7,hh*.12,hh*.57,xx+.03*hh,yy)
            peak=ring(7,hh*.25,hh*.91,xx+.07*hh,yy)
            a.loft('Glow',[neck,brim],[['#9FFFCC','#6FF7B8']],bottom=False,top=False)
            for j in range(7):
                k=(j+1)%7
                quad=[brim[j],brim[k],peak[k],peak[j]]
                if j==5 or (j==0 and size>.35):
                    spot(a,quad,'#FF529E','#FFCDD2')
                else:
                    a.face('Body',quad,vary(['#FF4D9C','#EC388E'],j))
                a.face('Body',[peak[j],peak[k],(xx+.07*hh,yy,hh)],vary(['#FF99BE','#FF69AE'],j))
    return a

def shelf():
    a=Model('glowcap_shelf',140,'#FFFFFF')
    n=9
    def arc(w,d,z,ruffle=0):
        return [(w*cos(pi*i/n),-d*sin(pi*i/n),z+ruffle*sin(3*pi*i/n)) for i in range(n+1)]
    rows=[arc(2.74,.88,-.36),arc(3.89,3.22,.32,.13),arc(4,3.37,.62,.12),
          arc(3.56,2.82,1.02,.13),arc(3.07,2.30,1.20,.07),
          arc(2.55,1.83,1.38,.05),arc(1.49,.96,1.62,.03)]
    colors=[['#C0FFE4','#60F8B0','#8FFFCE'],['#FFE0CD','#FFAEBD'],
            ['#FF3AA0','#ED3594'],['#FFA1BA','#FF86AA'],['#E3368F','#F1499A'],['#FF89B0','#FF6FA9']]
    for k,(low,high) in enumerate(zip(rows,rows[1:])):
        for i in range(n):
            a.face('Glow' if k==0 else 'Body',[low[i],high[i],high[i+1],low[i+1]],vary(colors[k],i))
        a.face('Glow' if k==0 else 'Body',[low[-1],high[-1],high[0],low[0]],vary(colors[k],0))
    a.face('Glow',rows[0],'#9AFFD8')
    a.face('Body',rows[-1][::-1],'#FF9CB7')
    return a

def lantern():
    a=Model('shaft_lantern',180,'#FFFFFF')
    # Tapered bracket in side elevation, with a flush rectangular mounting plate.
    def beam(outline,width,shades):
        rings=[[(x,y,z) for y,z in outline] for x in (-width/2,width/2)]
        a.loft('Body',rings,[shades],cap=GOLD)
    beam([(-.32,-.64),(0,-.64),(0,1.26),(-.32,1.26)],1.12,[GOLD,FRAME,GOLD,FRAME])
    beam([(-2.59,.55),(-1.86,.55),(-.24,-.34),(-.24,1.04),(-2.59,1.04)][::-1],.44,[GOLD,FRAME,FRAME,GOLD,WHITE])
    y=-2.32
    def rim(z,r,n=6):
        return ring(n,r,z,0,y,angle=pi/8)
    a.loft('Body',[rim(.05,1.23),rim(.30,1.08),rim(.64,.35)],[GOLD,FRAME])
    a.loft('Body',[rim(-3.76,0),rim(-3.17,1.13),rim(-2.91,1.21)],[FRAME,GOLD])
    for i in range(4):
        t=pi/4+tau*i/4
        def post(z,r):
            return ring(3,.166,z,r*cos(t),y+r*sin(t),angle=t)
        a.loft('Body',[post(-3,1.06),post(-1.55,1.37),post(.13,1.06)],[[GOLD,FRAME,GOLD]]*2,top=False,bottom=False)
    a.loft('Glow',[rim(-2.88,0),rim(-2.18,.84),rim(-1.27,1),rim(-.43,.73),rim(-.12,0)],
           [['#FF9E21','#FFC63C'],['#FFF09E','#FFD65B'],['#FFE47C','#FFF4B3'],['#FFCE4F','#FFE485']])
    return a

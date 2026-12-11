from forms6 import *

IDS=['ember_ore','ember_ingot','magma_cell','heat_engine','voltite_ore','bolt_crystal','volt_coil','storm_battery','stardust','starsteel','pocket_star']
EMBER=['#65253B','#86324B','#B84443','#632D47','#A43D46','#763048']
VOLT=['#DEAD17','#FFF273','#B7962C','#FFE23A','#E2B128']
AMETHYST=['#6749C3','#9BA6FF','#7C7AF2','#C7DDFF','#6972EB']
COSMIC=['#EF78D8','#B463C7','#FFA0EC','#C687EE','#E7ADEA']
def centered(a,maxsize=1.8):
    points=[p for shapes in a.faces.values() for pts,color in shapes for p in pts]
    lo=[min(p[i] for p in points) for i in range(3)]
    hi=[max(p[i] for p in points) for i in range(3)]
    scale=maxsize/max(b-c for b,c in zip(hi,lo))
    c=((lo[0]+hi[0])/2,(lo[1]+hi[1])/2,lo[2])
    for role,faces in a.faces.items():
        a.faces[role]=[([tuple((p[i]-c[i])*scale for i in range(3)) for p in pts],col) for pts,col in faces]
    return a
def slag(a,m=Z):
    outline=[(-.88,-.44),(-.44,-.80),(.12,-.76),(.43,-.73),(.98,-.30),
             (.88,.42),(.43,.73),(-.11,.72),(-.40,.68),(-.94,.32)]
    rows=[]
    for z,r,shift in [(0,.68,0),(.45,1.0,.02),(1.15,.73,-.08)]:
        rows.append([(x*r+shift,y*r,z+r*.10*sin(i*1.7) if z else 0)
                     for i,(x,y) in enumerate(outline)])
    a.face(B,xf(rows[0][::-1],m),EMBER[0])
    for j,(low,high) in enumerate(zip(rows,rows[1:])):
        for i in range(len(outline)):
            n=(i+1)%len(outline)
            hot=i in (2,7)
            paint=('#FF6422','#FF9C24')[j] if hot else EMBER[(i+2*j)%len(EMBER)]
            a.face(G if hot else B,xf([low[i],low[n],high[n],high[i]],m),paint)
    top=rows[-1]
    left=(-.27,-.09,1.30)
    right=(.018,-.06,1.27)
    for ids,peak,color in [([8,9,0,1,2],left,'#8E3947'),([3,4,5,6,7],right,'#AA4140')]:
        for j,k in zip(ids,ids[1:]):
            a.face(B,xf([top[j],top[k],peak],m),color if j%2 else EMBER[j%6])
    a.face(G,xf([top[2],top[3],right,left],m),'#FFBA37')
    a.face(G,xf([left,right,top[7],top[8]],m),'#FF8024')
def boltgem(a,m=Z,role=B):
    # The thick stepped lightning silhouette has a separate pale bevel and a violet cut face.
    prism(a,BOLT,[(-.23,.83),(-.15,1),(.13,1),(.23,.80)],[AMETHYST,'#6345A6',AMETHYST],m,role,cap='#B6BCFF')
def item(name):
    a=Model('item_'+name,220,'#FFFFFF')
    if name=='ember_ore':
        slag(a)
    if name=='ember_ingot':
        loop=[(-1,-.33),(-.77,-.59),(.79,-.59),(1,-.34),(1,.34),(.77,.59),(-.80,.59),(-1,.36)]
        prism(a,loop,[(0,.88),(.11,1),(.42,.91),(.51,.88)],[RED,'#DE4935',FIRE],cap='#FF8C3B')
        for x in (-.61,.61):
            prism(a,[(-.08,-.49),(.08,-.49),(.08,.49),(-.08,.49)],[(0,1),(.46,.95)],['#802D48'],transform(x,0,.06))
        badge(a,[(0,.63),(.45,0),(0,-.63),(-.45,0)],.48,transform(z=.508),PALE,G,depth=.025)
    if name=='magma_cell':
        lathe(a,[(0,.50),(.12,.66),(.28,.66),(.38,.50)],[F,RED,GOLD],n=6)
        lathe(a,[(.36,.49),(.58,.56),(1.13,.53),(1.36,.35)],[FIRE,'#FF942D',PALE],role=G,n=6)
        for t in (pi/8,pi*1.12):
            beam(a,(.52*cos(t),.52*sin(t),.24),(.38*cos(t),.38*sin(t),1.40),.066,RED,n=4)
        lathe(a,[(1.31,.42),(1.42,.42),(1.48,.27),(1.65,.26)],[F,GOLD,RED],n=6,cap=GOLD)
    if name=='heat_engine':
        prism(a,rounded(1.66,1.18,.18,1),[(0,.92),(.14,1),(.57,.94)],[RED,'#D34336'],cap=F)
        for sign in (-1,1):
            m=transform(sign*.36,.04,.36,ry=sign*.41)
            lathe(a,[(0,.30),(.40,.34),(.49,.45),(.67,.41),(.74,.25),(.99,.41)],[F,RED,FIRE,GOLD,RED],m,n=5)
        face=transform(0,-.56,.56,rx=pi/2)
        lathe(a,[(0,.44),(.16,.48),(.27,.29)],[GOLD,RED],face,n=6,cap=PALE)
        lathe(a,[(.27,.23),(.32,.17)],['#FFCE42'],face,G,6)
    if name=='voltite_ore':
        # A layered sulfur-yellow cleavage wedge, with a smaller adjacent lamella.
        for x,y,z,r,h in [(-.17,.08,0,.89,1.1),(.45,-.34,.02,.52,.72)]:
            m=transform(x,y,z,rz=.19)
            a.loft(B,[xf(ring(5,rad,lev,x=lev*.24,aspect=.66,angle=.28),m)
                      for lev,rad in [(0,r*.69),(h*.26,r),(h*.43,r*.89),(h*.52,r*.94),(h,r*.46)]],
                   [EDGE,VOLT,'#876329',VOLT],cap='#FFF075')
    if name=='bolt_crystal':
        boltgem(a,transform(rx=pi*.36))
    if name=='volt_coil':
        # A copper winding crosses a dark ferrite core between two ceramic contacts.
        m=transform(0,0,.67,rz=-.38,ry=1.46)
        path=[]
        for i in range(21):
            t=tau*i/8
            path.append(xf([((.49+.16*cos(q))*cos(t),(.49+.16*cos(q))*sin(t),-.79+1.58*i/20+.15*sin(q)) for q in (0,pi/2,pi,3*pi/2)],m))
        a.loft(B,[row[::-1] for row in path],[['#D67525','#FFDA55','#FFA329','#BA6424']]*20)
        lathe(a,[(-.88,.25),(.88,.25)],[F],m,n=5)
        for z in (-.89,.89):
            lathe(a,[(-.08,.46),(.08,.46)],[BLUE],m@transform(z=z),n=5,cap=TEAL)
    if name=='storm_battery':
        loop=rounded(1.46,.80,.13,1)
        prism(a,loop,[(0,.92),(.14,1),(.25,.95),(1.25,.95),(1.33,1),(1.48,.98)],[F,TEAL,VIO,ICE,EDGE],cap=BLUE)
        for x,r in ((-.39,.15),(.38,.21)):
            lathe(a,[(1.48,r),(1.70,r)],[GOLD],transform(x,0),n=6)
        badge(a,BOLT,.47,transform(0,-.389,.74,rx=pi/2),PALE,G,depth=.03)
    if name=='stardust':
        # A mound of coarse pink grit with two glinting grains.
        for x,y,r,h in [(-.23,.13,.76,.68),(.41,-.22,.46,.45),(-.49,-.29,.34,.33)]:
            rocky(a,x,y,0,r*2,h,int(r*100),[COSMIC,COSMIC,COSMIC],B)
        for x,y,z,r in ((.32,.17,.69,.32),(-.39,-.17,.72,.19)):
            cutstar(a,r,.10,[ICE,'#FFECFF',MINT],transform(x,y,z,rx=pi*.26),G,4,.29)
    if name=='starsteel':
        loop=[(-1.14,0),(-.71,-.36),(.72,-.36),(1.14,0),(.71,.36),(-.72,.36)]
        prism(a,loop,[(0,.83),(.12,1),(.35,1),(.50,.80)],[BLUE,'#80DBC9',ICE],cap='#DEFFF0')
        for x in (-.58,.58):
            prism(a,[(-.11,-.36),(.04,-.36),(.17,.36),(.02,.36)],[(0,1),(.027,1)],['#837AC7'],transform(x,0,.502))
        cutstar(a,.24,.032,['#B792F7',MINT],transform(0,0,.532),B,4,.31)
    if name=='pocket_star':
        face=transform(0,0,.94,rx=pi*.34)
        cutstar(a,1.04,.34,[PALE,'#FF8BD3','#FFD775','#FFF8D5','#FFB6CA'],face,G,5,.48)
        cutstar(a,.48,.15,[WHITE,ICE,'#FFFCDC'],face@transform(z=.235),G,5,.50)
        # An oblique mint orbit frames the sun from belt and icon cameras.
        band(a,[(-.035,1.01),(0,1.10),(.06,1.04),(.035,.95)],[MINT,ICE,'#B48CE8',MINT],transform(0,0,.92,rx=.39,ry=-.52),B,14)
        for x,y,z,r in [(.85,-.22,1.56,.20),(-.78,.07,.37,.13)]:
            cutstar(a,r,.065,[ICE,WHITE,MINT],transform(x,y,z,rx=pi*.31),G,4,.29)
    if G not in a.faces: a.tint=None
    return centered(a)


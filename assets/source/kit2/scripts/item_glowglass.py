from trinkets import *


def build():
    a=Kit('item_glowglass',[1.8,1.8],MINT)
    tilt=transform(rx=.92)
    face=rounded(1.76,1.32,.13,1)
    # The coloured lower bevel is exposed along the edge of the glass itself.
    enamel(a,face,[(-.12,.945),(-.064,1),(-.017,1)],
           ['#28CDA4','#57E8B9'],tilt,cap=MINT)
    enamel(a,face,[(-.017,1),(.061,1),(.133,.918)],
           [MINT,MINT],tilt,'Glow')
    for x,y,length,width in ((-.22,.05,.97,.100),(.04,-.03,.52,.055)):
        streak=[(-width/2,-length/2),(width/2,-length/2+.06),
                (width/2,length/2),(-width/2,length/2-.06)]
        enamel(a,streak,[(.132,1),(.138,1)],['#E6FFFA'],
               tilt @ transform(x,y,rz=-.59))
    pts=[v for vs,_,_ in a.parts.values() for v in vs]
    size=[max(v[i] for v in pts)-min(v[i] for v in pts) for i in range(3)]
    original=(1.76,.947,1.1856)
    for vs,_,_ in a.parts.values():
        vs[:]=[tuple(v[i]*original[i]/size[i] for i in range(3)) for v in vs]
    return ready(a)


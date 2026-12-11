from tracks import *


def build():
    a=Kit('splitter',[4,4],None,{'Spin':(0,0,.84)})
    # Four mitred ends share the diagonal edges of one continuous deck.
    sec=[SECTION[0],(0,0)]+SECTION[1:9]+[(0,.74)]+SECTION[9:]
    paint=[FRAME]+PAINT[:9]+[BELT]+PAINT[9:]
    for i in range(4):
        m=transform(rz=i*FRONT)
        a.solid([[(x,2,z) for x,z in sec],[(x,abs(x),z) for x,z in sec]],[paint],mat=m,cap=FRAME)
        _,faces,colors=a.parts['Body']
        faces.pop()
        colors.pop()
    a.drum([(.738,1.08),(.84,1.18)],[TEAL],n=8)
    a.drum([(.84,1.17),(1.02,1.23),(1.12,1.10)],[YELLOW,YELLOW],'Spin',n=8)
    # Three forked spokes meet at a single central dot on the moving hub.
    fork=[(-.10,-.33),(-.28,-.33),(0,-.83),(.28,-.33),(.10,-.33),(.10,.1),(-.10,.1)]
    for r in (-FRONT,0,FRONT):
        enamel(a,fork,[(1.119,1),(1.149,1)],[FRAME],transform(rz=r),'Spin')
    return a.finish()

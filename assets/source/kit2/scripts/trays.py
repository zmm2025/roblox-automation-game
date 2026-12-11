from trinkets import *


DECK = .74


def socket_openings(a):
    cutter=Kit('sockets',[],None)
    half=a.footprint[0]/2
    for x in cell_centres(a.footprint[0]):
        sockets=[(x,-half,0)]
        if a.name!='forge':
            sockets.extend([(x,half,math.pi),(-half,x,-FRONT),(half,x,FRONT)])
        for px,py,rot in sockets:
            # Run the opening back into the casting. Its lip is the same
            # continuous plate as the landing outside.
            h=1.20 if a.name=='forge' else 1.48 if a.name=='cracker' else 1.86
            section=[(-1.21,DECK+.001),(1.21,DECK+.001),(1.21,h-.16),
                     (1.02,h),(-1.02,h),(-1.21,h-.16)]
            depth=2.48 if half==6 else 1.93
            cutter.solid([[(x,y,z) for x,z in section] for y in (depth,.94 if py==-half and rot==0 else .40)],
                         [FRAME],mat=transform(px,py,rz=rot))
    verts,faces,_=cutter.parts['Body']
    a.cutters['Body']=(verts,faces,FRAME)


def cell_centres(width):
    return list(range(2-width//2, width//2, 4))


def output_apron(a, open_centre=False):
    width = a.footprint[0]
    half = width/2
    # The leading face sits on the grid line. The short corner bevels leave
    # the long straight section flush with the end of a docked conveyor.
    levels = [(.035, width-.46, .25), (.17, width-.16, .32),
              (.46, width-.16, .32), (.57, width-.16, .32),
              (DECK, width-.26, .27)]
    rings = []
    for z,w,radius in levels:
        depth = w+.16
        rings.append([(x,y,z) for x,y in rounded(w,depth,radius,1)])
    # Keep the deck level right to the belt. Only the sides taper at the top.
    rings[-1]=[(x,y,DECK) for x,y in rounded(width-.26,width,.27,1)]
    edge_colors = [FRAME, FRAME, TEAL, TEAL]
    if open_centre:
        hole = [(x,y+.32) for x,y in rounded(5.7,5.40,.47,1)]
        for z in (DECK, .035):
            rings.append([(x,y,z) for x,y in hole])
        loop_band(a,rings,edge_colors+[BELT,FRAME,FRAME])
    else:
        a.solid(rings,edge_colors,cap=BELT)
    # A pair of short belt-colored corner guards frames the entire apron.
    for sign in (-1,1):
        x=sign*(half-.32)
        guard=[]
        for z,w,d in ((.725,.34,.89),(.84,.31,.82),(.92,.20,.69)):
            guard.append([(sx*w/2,sy*d/2,z) for sx,sy in ((-1,-1),(1,-1),(1,1),(-1,1))])
        a.solid(guard,[FRAME,TEAL],mat=transform(x,-half+.53),cap=TEAL)
    # Broad enough to read above the furnace door and the press bed.
    outline=[(-.92,.35),(-.92,-.05),(0,-.48),(.92,-.05),(.92,.35),(0,-.075)]
    for x in cell_centres(width):
        enamel(a,outline,[(DECK-.012,1),(.766,1)],[YELLOW],
               transform(x,-half+.54))


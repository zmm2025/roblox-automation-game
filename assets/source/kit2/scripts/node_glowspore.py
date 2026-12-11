from minerals import *


def build():
    a=Kit('node_glowspore',[8,8],MINT)
    mound(a,HOLLOW)
    for spec in ((-2.42,.87,.70,1.47,-.14,True,8),(1.92,1.43,.74,1.16,.17,False,7),
                 (-1.72,-2.07,.70,.73,-.29,False,7)):
        mushroom(a,*spec)
    return flat(a.finish())

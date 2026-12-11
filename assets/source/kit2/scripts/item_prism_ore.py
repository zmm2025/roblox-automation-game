from minerals import *


def build():
    a=Kit('item_prism_ore',[1.8,1.8],ICE)
    a.profile([(0,circle(7,.59,.44)),(.18,circle(7,.77,.52)),(.42,circle(7,.57,.39))],
              [COBALT,COBALT])
    shard(a,-.22,.04,.31,.37,1.44,2.85,.22,5)
    shard(a,.24,-.04,.26,.29,.99,-.31,.42,5)
    return flat(a.finish())

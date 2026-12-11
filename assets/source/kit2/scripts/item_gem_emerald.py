from trinkets import *


def build():
    a=Kit('item_gem_emerald',[1.8,1.8],'#24DC8D')
    loop=rounded(1.79,1.04,.27,1)
    enamel(a,loop,[(0,.57),(.25,.85),(.49,1),(.55,1),
                   (.68,.82),(.72,.79),(.85,.60)],[a.tint]*6,role='Glow')
    return ready(a)

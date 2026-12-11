from kit import *


def build():
    a=Kit('item_sunstone_bar',[1.8,1],PALE)
    a.case([(0,1.67,.89,.10),(.06,1.80,1.0,.13),(.19,1.80,1.0,.13),
            (.65,1.54,.77,.12),(.73,1.39,.64,.10)],
           [GOLD,GOLD,GOLD,GOLD],steps=1)
    # A luminous inset runs diagonally across the top.
    slot=[(-.24,-.291),(.01,-.291),(.24,.291),(-.01,.291)]
    a.profile([(.729,slot),(.748,[(x*.95,y*.97) for x,y in slot])],[PALE],'Glow')
    return a.finish()


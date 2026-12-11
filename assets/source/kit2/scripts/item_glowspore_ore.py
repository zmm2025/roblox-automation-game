from minerals import *


def build():
    a=Kit('item_glowspore_ore',[1.8,1.8],MINT)
    mushroom(a,0,0,0,.93,0,False,7)
    return flat(a.finish())

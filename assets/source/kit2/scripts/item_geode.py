from minerals import *


def build():
    a=Kit('item_geode',[1.8,1.8],MINT)
    shale(a,transform(),1,6)
    return flat(a.finish())

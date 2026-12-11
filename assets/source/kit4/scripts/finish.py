"""Finish the plates with Pillow. Run after the Blender review passes."""
from pathlib import Path
from PIL import Image, ImageDraw, ImageChops, ImageFont
import math
ROOT=Path(__file__).resolve().parents[1]
OUT=ROOT/'renders'
NAMES={
 'generator':'Generator','sorter':'Sorter','tube_in':'Tube Launcher','tube_out':'Tube Catcher',
 'ember_ore':'Emberstone','ember_ingot':'Ember Ingot','magma_cell':'Magma Cell','heat_engine':'Blaze Engine',
 'voltite_ore':'Voltite','bolt_crystal':'Bolt Crystal','volt_coil':'Volt Coil','storm_battery':'Storm Battery',
 'stardust':'Stardust','starsteel':'Starsteel','pocket_star':'Pocket Star',
 'core_boost':'Core Boost','belt_speed':'Belt Speed','power':'Power','recore':'Recore','star_beacon':'Star Beacon','cargo_channel_dot':'Cargo channel'}
LILAC='#D4C8E7'
BG='#1F182C'
def font(size,bold=False):
    return ImageFont.truetype('segoeuib.ttf' if bold else 'segoeui.ttf',size)
def txt(d,p,s,size,color=LILAC,bold=False,anchor=None):
    d.text(p,s,fill=color,font=font(size,bold),anchor=anchor)
def icons():
    folder=ROOT/'icons'
    for key in NAMES:
        path=folder/f'icon_{key}.png'
        if key=='cargo_channel_dot':
            # White RGB under every covered pixel keeps even the antialiased edge tint-neutral.
            alpha=Image.new('L',(1024,1024))
            ImageDraw.Draw(alpha).ellipse((100,100,923,923),fill=255)
            icon=Image.new('RGBA',(256,256),'white')
            icon.putalpha(alpha.resize(icon.size,Image.Resampling.LANCZOS))
            icon.save(path)
            continue
        im=Image.open(path).convert('RGBA')
        if im.size==(256,256):continue
        assert im.size==(512,512)
        mask=im.getchannel('A')
        outline=mask.copy()
        for step in range(64):
            angle=step*math.tau/64
            outline=ImageChops.lighter(outline,ImageChops.offset(mask,round(12*math.cos(angle)),round(12*math.sin(angle))))
        under=Image.new('RGBA',im.size,'#1B1330')
        under.putalpha(outline)
        under.alpha_composite(im)
        under.resize((256,256),Image.Resampling.LANCZOS).save(path)
    sheet=Image.new('RGB',(1410,1004),'#2B2140')
    d=ImageDraw.Draw(sheet)
    txt(d,(38,20),'Factory icons',37,'#F2EAFB',True)
    rows=[list(NAMES)[:4],list(NAMES)[4:8],list(NAMES)[8:12],list(NAMES)[12:15],list(NAMES)[15:]]
    labels=['BUILD','MAGMA FALLS','STORM VAULT','STAR CORE','INTERFACE']
    for j,row in enumerate(rows):
        y=93+j*179
        d.line((38,y-12,1372,y-12),fill='#503F66',width=1)
        txt(d,(38,y+56),labels[j],17,'#C4ACD8',True)
        for k,n in enumerate(row):
            x=270+k*192
            img=Image.open(folder/f'icon_{n}.png').convert('RGBA').resize((145,145),Image.Resampling.LANCZOS)
            sheet.paste(img,(x-72,y-8),img)
            txt(d,(x,y+135),NAMES[n],19,'#F2EAFB',anchor='mt')
    sheet.save(OUT/'icons_sheet.png')
def item_sheet():
    canvas=Image.new('RGB',(1560,1045),BG)
    d=ImageDraw.Draw(canvas)
    txt(d,(42,18),'Conveyor cargo',39,'#F4EAFB',True)
    txt(d,(42,84),'Earlier layers and gem cuts',23,LILAC,True)
    ref=Image.open(ROOT/'work/belt_0.png').convert('RGB')
    ref.thumbnail((1476,157))
    canvas.paste(ref,(42,119))
    rows=[list(NAMES)[4:8],list(NAMES)[8:12],list(NAMES)[12:15]]
    txt(d,(1122,302),'Small belt view',22,LILAC,True)
    txt(d,(1122,333),'About 32 pixels per cell',17,LILAC)
    for j,row in enumerate(rows):
        y=299+244*j
        col=['#FFB271','#FFE35F','#EDA2EE'][j]
        d.line((42,y-12,1518,y-12),fill='#4B3B5B')
        txt(d,(42,y+74),['Magma Falls','Storm Vault','Star Core'][j],29,col,True)
        strip=Image.open(ROOT/f'work/belt_{j+1}.png').convert('RGB')
        # Preserve the same scale between the three production lines.
        strip=strip.resize((int(strip.width*.70),int(strip.height*.70)),Image.Resampling.LANCZOS)
        x0=350
        canvas.paste(strip,(x0,y))
        small=strip.resize((round(strip.width*.205),round(strip.height*.205)),Image.Resampling.LANCZOS)
        canvas.paste(small,(1122,y+81))
        for k,n in enumerate(row):
            txt(d,(x0+(k+.5)*strip.width/len(row),y+201),NAMES[n],20,'#FAF1FF',anchor='mt')
    canvas.save(OUT/'group_items.png')
def wall_sheet():
    canvas=Image.new('RGB',(1640,1078),BG)
    d=ImageDraw.Draw(canvas)
    txt(d,(42,18),'Cave wall tiles',38,'#F8EFFF',True)
    txt(d,(42,82),'Tile B has a fan of long, narrow faces on the original wall. Both replacements use six courses of rock.',22,LILAC)
    for j,(v,label) in enumerate([('old','Original tiles at double height'),('new','Remodeled at 42 studs')]):
        y=135+459*j
        txt(d,(42,y),label,25,'#F9D998' if j==0 else '#ADF8DD',True)
        for k,(vname,mode) in enumerate([(vname,mode) for vname in 'ab' for mode in ('wall','wire')]):
            im=Image.open(ROOT/f'work/{mode}_{v}_{vname}.png').convert('RGB')
            im=im.resize((306,376),Image.Resampling.LANCZOS)
            x=42+k*398
            canvas.paste(im,(x,y+43))
            txt(d,(x,y+423),f'Tile {vname.upper()}   '+('surface' if mode=='wall' else 'edges'),18)
    canvas.save(OUT/'walls_before_after.png')
if __name__=='__main__':
    icons()
    item_sheet()
    wall_sheet()


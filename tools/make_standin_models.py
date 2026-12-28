import math
def R(ax,deg):
    a=math.radians(deg);c,s=math.cos(a),math.sin(a)
    return {'x':[1,0,0,0,c,-s,0,s,c],'y':[c,0,s,0,1,0,-s,0,c],'z':[c,-s,0,s,c,0,0,0,1]}[ax]
def T(p,r=None): 
    b=r or [1,0,0,0,1,0,0,0,1]; return "Transform3D(%s)"%", ".join("%.5g"%v for v in b+list(p))
class S:
    def __init__(s): s.sub=[];s.nodes=[];s.ext=[]
    def mat(s,id,col,rough,metal=0.,extra=""): s.sub.append(f'[sub_resource type="StandardMaterial3D" id="{id}"]\nalbedo_color = Color({col}, 1)\nroughness = {rough}\nmetallic = {metal}\n{extra}')
    def box(s,name,size,pos,mat,parent=".",rot=None):
        s.sub.append(f'[sub_resource type="BoxMesh" id="{name}"]\nmaterial = SubResource("{mat}")\nsize = Vector3({size[0]}, {size[1]}, {size[2]})\n'); s.mesh(name,pos,parent,rot)
    def cyl(s,name,r1,r2,h,pos,mat,parent=".",rot='z',seg=20):
        s.sub.append(f'[sub_resource type="CylinderMesh" id="{name}"]\nmaterial = SubResource("{mat}")\ntop_radius = {r1}\nbottom_radius = {r2}\nheight = {h}\nradial_segments = {seg}\nrings = 1\n')
        s.mesh(name,pos,parent,{'z':R('x',-90),'y':None,'x':R('z',90)}[rot] if isinstance(rot,str) else rot)
    def cap(s,name,r,h,pos,mat,parent,rot):
        s.sub.append(f'[sub_resource type="CapsuleMesh" id="{name}"]\nmaterial = SubResource("{mat}")\nradius = {r}\nheight = {h}\nradial_segments = 16\nrings = 4\n'); s.mesh(name,pos,parent,rot)
    def mesh(s,name,pos,parent,rot): s.nodes.append(f'[node name="{name}" type="MeshInstance3D" parent="{parent}"]\ntransform = {T(pos,rot)}\ncast_shadow = 0\nmesh = SubResource("{name}")\n')
    def node(s,name,pos=None,parent=".",typ="Node3D",extra="",rot=None): s.nodes.append(f'[node name="{name}" type="{typ}" parent="{parent}"]\n'+(f'transform = {T(pos,rot)}\n' if pos else '')+extra)
    def write(s,path,rootname,typ="Node3D",extra=""):
        open(path,'w').write("[gd_scene format=3]\n\n"+"\n".join(s.ext)+"\n\n"+"\n".join(s.sub)+f'\n[node name="{rootname}" type="{typ}"]\n{extra}\n'+"\n".join(s.nodes))
# ---- rifle stand-in (forward is -Z, scope axis 0.103 above origin)
r=S(); r.mat("tan","0.27, 0.22, 0.155",.72); r.mat("black","0.035, 0.036, 0.038",.5,.35); r.mat("steel","0.16, 0.16, 0.165",.36,.9); r.mat("glove","0.10, 0.085, 0.065",.95); r.mat("sleeve","0.30, 0.26, 0.19",.95); r.mat("glass","0.03, 0.035, 0.06",.05,.6)
r.box("Receiver",(.042,.05,.30),(0,.028,-.10),"black"); r.box("Rail",(.022,.012,.42),(0,.058,-.17),"black")
r.box("Chassis",(.048,.04,.36),(0,-.008,-.10),"tan"); r.box("Forend",(.052,.056,.40),(0,.012,-.44),"tan")
for i in range(5):
    r.box(f"SlotL{i}",(.003,.014,.045),(-.0265,.014,-.30-.066*i),"black"); r.box(f"SlotR{i}",(.003,.014,.045),(.0265,.014,-.30-.066*i),"black")
r.cyl("Barrel",.0105,.0135,.52,(0,.026,-.86),"steel"); r.cyl("Brake",.0185,.0185,.10,(0,.026,-1.15),"black")
r.box("BrakeVentA",(.04,.018,.014),(0,.026,-1.13),"steel"); r.box("BrakeVentB",(.04,.018,.014),(0,.026,-1.165),"steel")
r.box("StockTube",(.036,.036,.20),(0,.006,.14),"tan"); r.box("Butt",(.042,.12,.10),(0,-.022,.28),"tan"); r.box("Cheek",(.034,.022,.14),(0,.048,.19),"tan"); r.box("Pad",(.042,.125,.018),(0,-.022,.338),"black")
r.box("Grip",(.034,.10,.045),(0,-.068,.055),"black",rot=R('x',-18)); r.box("Guard",(.012,.004,.07),(0,-.045,-.005),"black")
r.cyl("ScopeTube",.017,.017,.27,(0,.103,-.13),"black"); r.cyl("ScopeBell",.031,.018,.09,(0,.103,-.305),"black"); r.cyl("ScopeHood",.031,.031,.055,(0,.103,-.375),"black"); r.cyl("ScopeEye",.0225,.0225,.075,(0,.103,.04),"black"); r.cyl("Lens",.0285,.0285,.002,(0,.103,-.4035),"glass"); r.cyl("EyeLens",.0195,.0195,.002,(0,.103,.078),"glass")
r.cyl("TurretTop",.0145,.0145,.03,(0,.131,-.15),"black",rot='y'); r.cyl("TurretSide",.0135,.0135,.03,(.029,.103,-.15),"black",rot='x')
r.box("MountA",(.032,.034,.024),(0,.078,-.055),"black"); r.box("MountB",(.032,.034,.024),(0,.078,-.215),"black")
r.node("Bolt",(0,.03,-.02)); r.cyl("BoltBody",.0085,.0085,.13,(0,0,.01),"steel","Bolt"); r.cyl("BoltArm",.0045,.0045,.05,(.036,-.012,.02),"steel","Bolt",R('z',68)); r.cyl("BoltKnob",.0105,.0085,.026,(.064,-.024,.02),"black","Bolt",R('z',68))
r.node("Magazine",(0,-.055,-.135)); r.box("MagBody",(.028,.085,.095),(0,0,0),"black","Magazine"); r.box("MagBase",(.032,.008,.10),(0,-.045,0),"tan","Magazine")
r.node("Muzzle",(0,.026,-1.22))
r.cap("LeftForearm",.041,.40,(-.115,-.13,-.24),"sleeve",".",[.80,.42,.43, -.18,.86,-.47, -.57,.30,.77]); r.cap("LeftHand",.036,.115,(-.014,-.045,-.42),"glove",".",R('x',72))
for i in range(4): r.cap(f"LFinger{i}",.0095,.062,(.030,-.004,-.385-.021*i),"glove",".",R('z',8))
r.cap("RightForearm",.041,.38,(.105,-.19,.20),"sleeve",".",[.86,-.36,-.35, .13,.83,-.54, .49,.42,.76]); r.cap("RightHand",.034,.11,(.020,-.062,.052),"glove",".",R('x',-18))
for i in range(4): r.cap(f"RFinger{i}",.009,.052,(-.012,-.040-.019*i,.022+.006*i),"glove",".",R('y',90))
r.write("assets/models/rifle_standin.tscn","RifleStandin")
# ---- target
t=S(); t.ext=['[ext_resource type="Script" path="res://game/world/target.gd" id="s"]','[ext_resource type="Texture2D" path="res://assets/textures/steel_albedo_height.png" id="a"]','[ext_resource type="Texture2D" path="res://assets/textures/steel_normal_rough_ao.png" id="n"]']
tex='albedo_texture = ExtResource("a")\nuv1_triplanar = true\nuv1_scale = Vector3(1.4, 1.4, 1.4)\n'
t.mat("plate","1, 1, 1",.6,.0,tex); t.mat("headp","1, 0.42, 0.22",.55,.0,tex); t.mat("post","0.22, 0.17, 0.13",.8,.4)
t.sub.append('[sub_resource type="BoxShape3D" id="bshape"]\nsize = Vector3(0.46, 0.95, 0.05)\n\n[sub_resource type="BoxShape3D" id="hshape"]\nsize = Vector3(0.2, 0.26, 0.05)\n')
t.node("Plate",(0,.15,0))
t.box("Torso",(.46,.95,.02),(0,.875,0),"plate","Plate"); t.box("Skull",(.20,.26,.02),(0,1.50,0),"headp","Plate"); t.box("Neck",(.09,.05,.018),(0,1.36,0),"plate","Plate")
t.box("LegL",(.05,.5,.03),(-.13,.2,0),"post","Plate"); t.box("LegR",(.05,.5,.03),(.13,.2,0),"post","Plate")
t.box("Foot",(.6,.10,.5),(0,.05,0),"post",".")
for n,sh,y in (("Body","bshape",.875),("Head","hshape",1.5)):
    t.node(n,(0,y,0),"Plate","AnimatableBody3D","collision_layer = 2\ncollision_mask = 0\nsync_to_physics = false\n")
    t.node("Shape",None,f"Plate/{n}","CollisionShape3D",f'shape = SubResource("{sh}")\n')
t.node("Sign",(1.0,.55,0),".","Label3D",'pixel_size = 0.004\nshaded = true\ndouble_sided = true\nalpha_cut = 1\nmodulate = Color(0.95, 0.93, 0.88, 1)\noutline_modulate = Color(0.08, 0.07, 0.06, 1)\ntext = "100"\nfont_size = 96\noutline_size = 30\n',R('y',180))
s=open; t.write("world/target.tscn","Target","Node3D",'script = ExtResource("s")')
txt=open("world/target.tscn").read().replace("cast_shadow = 0\n",""); open("world/target.tscn","w").write(txt)
# ---- pistol stand-in (forward is -Z, sight line 0.0625 above origin)
p=S(); p.mat("black","0.035, 0.036, 0.038",.5,.35); p.mat("steel","0.10, 0.10, 0.105",.38,.85); p.mat("glove","0.10, 0.085, 0.065",.95); p.mat("sleeve","0.30, 0.26, 0.19",.95); p.mat("dot","0.75, 0.75, 0.7",.6)
p.box("Frame",(.024,.024,.150),(0,.018,-.045),"black"); p.box("Grip",(.027,.105,.046),(0,-.038,.034),"black",rot=R('x',-14)); p.box("GuardFront",(.010,.030,.005),(0,-.008,-.052),"black"); p.box("GuardBase",(.010,.004,.056),(0,-.022,-.024),"black"); p.box("Trigger",(.006,.020,.005),(0,-.004,-.018),"steel")
p.node("Slide",(0,.043,-.030)); p.box("SlideBody",(.026,.028,.182),(0,0,-.004),"steel","Slide"); p.box("RearL",(.008,.007,.008),(-.0078,.0172,.078),"black","Slide"); p.box("RearR",(.008,.007,.008),(.0078,.0172,.078),"black","Slide"); p.box("Front",(.0035,.007,.005),(0,.0172,-.086),"black","Slide"); p.box("FrontDot",(.0022,.0022,.001),(0,.0188,-.0832),"dot","Slide")
p.cyl("Bore",.0062,.0062,.012,(0,.043,-.126),"black")
p.node("Magazine",(0,-.042,.035)); p.box("MagBody",(.020,.100,.036),(0,0,0),"steel","Magazine",R('x',-14)); p.box("MagBase",(.028,.009,.050),(0,-.056,.014),"black","Magazine",R('x',-14))
p.node("Muzzle",(0,.043,-.14))
p.cap("RightHand",.021,.085,(.012,-.040,.046),"glove",".",R('x',-14)); p.cap("RightForearm",.034,.40,(.090,-.235,.125),"sleeve",".",[.93,-.36,-.05, .35,.87,-.35, .17,.31,.94])
for i in range(3): p.cap(f"RFinger{i}",.0088,.050,(-.006,-.022-.020*i,.008+.005*i),"glove",".",R('y',90))
p.cap("LeftHand",.021,.085,(-.014,-.046,.030),"glove",".",R('x',-14)); p.cap("LeftForearm",.034,.42,(-.120,-.235,.115),"sleeve",".",[.88,.46,.08, -.45,.83,-.33, -.22,.25,.94])
for i in range(3): p.cap(f"LFinger{i}",.0088,.052,(.006,-.026-.020*i,.002+.005*i),"glove",".",R('y',90))
p.write("assets/models/pistol_standin.tscn","PistolStandin")

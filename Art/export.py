"""Build the two original runtime rigs using the public Rive 7 file format.
Usage: RIVE=/path/to/rive python3 Art/export.py. The editable vector source
is shared across stages; component IDs are resolved by the writer per file.
"""
import functools
import json
import math
import os
from pathlib import Path
import struct
import subprocess
import xml.etree.ElementTree as ET

HERE = Path(__file__).resolve().parent
CLI = os.environ.get("RIVE", "rive")
OUT = HERE.parent / "App/Resources"
@functools.lru_cache(None)
def schema(tag):
    spec = json.loads(subprocess.check_output([CLI, "schema", tag, "--json"]))
    return spec["typeKey"], {p["name"]: p for p in spec["properties"]}

def varuint(number):
    number = int(number)
    out = bytearray()
    while number >= 128:
        out.append((number & 127) | 128)
        number >>= 7
    out.append(number)
    return out

class Rig:
    def __init__(self, stage):
        self.output = bytearray(b"RIVE\x07\x00\x00\x00")
        self.names = {}
        self.count = 0
        self.stage = stage
        self.animations = []
        self.obj("Backboard")
        tree = ET.parse(HERE / "Pup/scene.rml").getroot()[0]
        if stage == 2:
            for node in tree.iter("Node"):
                if node.get("name") == "Torso":
                    node.attrib.update(scaleX="1.09", scaleY="1.07", x="-14", y="-16")
                if node.get("name") == "Head":
                    node.attrib.update(scaleX="0.95", scaleY="0.95", x="9", y="7")
            for stop in tree.iter("GradientStop"):
                if stop.get("colorValue") == "FFB17A55": stop.set("colorValue", "FF996341")
        # Add local pivots without moving any drawable in the neutral portrait.
        pup = tree.find("./Node[@name='Pup']")
        paws = pup.find("./Node[@name='Paws']")
        for shape, name in zip(list(paws), ("FarPaw", "NearPaw")):
            self.wrap(paws, [shape], name, float(shape.get("x")), float(shape.get("y")))
        self.wrap(pup, pup.findall("Shape"), "Tail", 265, 298)
        self.wrap(pup, [pup.find("./Node[@name='Head']")], "GazeHead", 0, 0)
        self.component(tree, None)

    @staticmethod
    def wrap(parent, children, name, x, y):
        pivot = ET.Element("Node", name=name, x=str(x), y=str(y))
        parent.insert(list(parent).index(children[0]), pivot)
        for child in children:
            parent.remove(child)
            for key, offset in (("x", x), ("y", y)):
                child.set(key, str(float(child.get(key, 0)) - offset))
            pivot.append(child)

    def obj(self, tag, **attrs):
        key, props = schema(tag)
        self.output.extend(varuint(key))
        for name, value in attrs.items():
            p = props[name]
            self.output.extend(varuint(p["key"]))
            kind = p["type"]
            if kind == "String":
                data = str(value).encode()
                self.output.extend(varuint(len(data)) + data)
            elif kind == "double": self.output.extend(struct.pack("<f", float(value)))
            elif kind in ("Color", "color"): self.output.extend(struct.pack("<I", int(str(value), 16)))
            elif kind == "bool": self.output.append(value in ("true", 1, True))
            else:
                values = {v["name"]:v["value"] for v in p.get("values", [])}
                self.output.extend(varuint(values.get(value,value)))
        self.output.append(0)

    def component(self, node, parent):
        i = self.count
        self.count += 1
        attrs = {k:v for k,v in node.attrib.items() if k != "id"}
        if parent is not None: attrs["parentId"] = parent
        if node.tag == "Node":
            self.names[attrs["name"]] = i
            if attrs["name"] in ("Scarf","Kelp","Eyelids","Perch","Silver","SeaGlass","Moonstone","Meal"):
                attrs["opacity"] = 0
        self.obj(node.tag, **attrs)
        # Preserve the scene order, including drawable siblings and vertices.
        children = list(node)
        for child in children: self.component(child, i)

    def anim(self, name, tracks, duration=60, loop=False):
        self.animations.append(name)
        self.obj("LinearAnimation", name=name, duration=duration, fps=30, loopValue=1 if loop else 0)
        for part, props in tracks.items():
            self.obj("KeyedObject",objectId=self.names[part])
            for prop, frames in props.items():
                self.obj("KeyedProperty",propertyKey=schema("Node")[1][prop]["key"])
                for pos,value,*interpolation in frames:
                    self.obj("KeyFrameDouble",frame=pos,value=value,interpolationType=interpolation[0] if interpolation else 1)

    def build(self):
        def wave(values,length=60):
            return [(round(i*length/(len(values)-1)),v) for i,v in enumerate(values)]
        # Three small idle gestures interleave over a 36-second repeating cycle.
        self.anim("Float",{"Pup":{"y":wave([0,-3,0,3,0]*9,1080)},"Head":{"rotation":[(0,0),(240,0),(265,-.025),(285,0),(560,0),(585,.022),(605,0),(1080,0)]},"Paws":{"y":[(0,0),(320,0),(332,-6),(350,0),(760,0),(790,-4),(815,0),(1080,0)]}},1080,True)
        for name,part,prop,values in [
            ("Waiting","Head","rotation",[0,-.038,-.016,0]),("Celebrating","Paws","y",[0,-9,-3,-8,0]),
            ("Sleep","Head","y",[4,6,4]),("Pause","Pup","y",[4,7,4]),("Peckish","Paws","y",[0,3,-2,3,0]),("Hungry","Head","y",[3,5,3]),
            ("Eat","Stone","y",[0,-14,-4,-13,-4,-12,0]),("Wiggle","Head","rotation",[0,-.06,.05,-.03,0]),
            ("Splash","Paws","y",[0,-12,6,-5,0]),("Juggle","Stone","y",[0,-46,-5,-28,0]),
            ("Roll","Pup","rotation",[0,.06,-.09,.03,0]),("Look","Head","y",[0,-8,-4,0]),("Paws","Paws","y",[0,-13,-8,0]),("Dive","Pup","y",[0,16,82,88,-14,0])]:
            tracks={part:{prop:wave(values)}}
            duration = 60
            if name == "Eat":
                cracks = [(0,0),(7,-5),(10,4),(15,0),(27,-5),(30,4),(35,0),(47,-5),(50,4),(60,0)]
                tracks.update({
                    "Meal": {"opacity": [(0,1),(49,1),(60,0)], "y": cracks},
                    "Paws": {"y": cracks},
                    "Head": {"y": [(0,0),(10,2),(14,0),(30,2),(34,0),(50,2),(54,0),(60,0)]},
                })
            if name == "Dive":
                duration = 12
                tracks["Pup"]["y"] = [(0,6),(4,16),(9,70),(12,88)]
            if name=="Hungry": tracks["Paws"]={"y":wave([3,6,3])}
            self.anim(name,tracks,duration,name in ("Waiting","Celebrating","Sleep","Pause","Peckish","Hungry"))
        def paw_motion(spread, lift, angle):
            # Mirrored rotations turn each paw about its own pivot.
            return {
                "FarPaw": {"rotation": angle, "x": [(f,229.818+x) for f,x in spread]},
                "NearPaw": {"rotation": [(f,-v) for f,v in angle], "x": [(f,168.446-x) for f,x in spread]},
                "Paws": {"y": lift},
            }
        catch = paw_motion([(0,0),(7,10),(8,10),(9,0),(12,0)],
                           [(0,0),(7,-11),(8,-11),(9,0),(12,0)],
                           [(0,0),(7,-0.30),(8,-0.30),(9,0),(12,0)])
        catch["Meal"] = {"opacity": [(0,0,0),(9,1),(12,1)]}
        self.anim("Catch", catch, 12)
        crouch = paw_motion([(0,0),(8,-8),(18,-8)], [(0,0),(12,4),(18,4)],
                            [(0,0),(12,0.20),(18,0.20)])
        crouch.update({"Pup":{"y":[(0,0),(8,0),(18,6)]}, "Head":{"y":[(0,0),(4,-8),(14,4),(18,4)]}})
        self.anim("Crouch", crouch, 18)
        emerge = paw_motion([(0,0),(6,21),(11,21),(18,0)], [(0,0),(6,-18),(11,-18),(18,0)],
                            [(0,0),(6,-0.65),(11,-0.65),(18,0)])
        self.anim("Emerge", emerge, 18)
        for name,parts in [
            ("Groom",{"Paws":{"y":wave([0,-22,-12,-20,0])},"Head":{"rotation":wave([0,.018,-.018,0])}}),
            ("Yawn",{"Eyelids":{"opacity":wave([0,1,1,0])},"Head":{"y":wave([0,-4,-6,0])}}),
            ("Polish",{"Stone":{"x":wave([0,7,-5,4,0])},"Paws":{"y":wave([0,-5,1,-4,0])}}),
            ("Stretch",{"Pup":{"y":wave([0,-3,-6,0])},"Paws":{"x":wave([0,3,0])}})]:
            self.anim(name,parts)
        # Independent layers keep eye direction, keepsake and coat while the body poses.
        layers = []
        def layer(name, states):
            for title, parts, conditions in states: self.anim(title,parts,1,True)
            layers.append((name,states))
        def opacity(value): return {"opacity":[(0,value)]}
        restful = ["Eyelids","Kelp","Scarf","Perch"]
        def costume(*visible): return {part:opacity(int(part in visible)) for part in restful}
        layer("Costume",[
            ("Awake",costume(),[("mode",0,0)]),
            ("Perched",costume("Perch"),[("mode",0,1),("inWater",0,0)]),
            ("Waiting afloat",costume(),[("mode",0,1),("inWater",0,1)]),
            ("Award",costume(),[("mode",0,2)]),("Wrapped",costume("Eyelids","Kelp"),[("mode",0,3)]),
            ("Scarf nap",costume("Eyelids","Scarf"),[("mode",0,4)])])
        for value in (-1, 0, 1):
            self.anim("Aim "+str(value), {"Eyes":{"x":[(0,value*2.4)]},
                                          "GazeHead":{"x":[(0,value*3)]}}, 1, True)
        self.anim("Tail still", {"Tail":{"rotation":[(0,0)]}}, 24, True)
        self.anim("Tail paddle", {"Tail":{"rotation":wave([0,-0.11,0,0.09,0],24)}}, 24, True)
        layer("Face partner",[("Centre",{"Head":{"x":[(0,0)]}},[("waitingSide",0,0)]),("Left",{"Head":{"x":[(0,-3)]}},[("waitingSide",0,-1)]),("Right",{"Head":{"x":[(0,3)]}},[("waitingSide",0,1)])])
        layer("Keepsake",[("Rock "+str(i),{"SeaGlass":opacity(int(i==1)),"Moonstone":opacity(int(i==2))},[("rock",0,i)]) for i in (0,1,2)])
        layer("Whiskers",[("Warm",{"Silver":opacity(0)},[("coat",0,0)]),("Silver",{"Silver":opacity(1)},[("coat",5,0)])])
        self.obj("StateMachine",name="Companion")
        inputs=["hunger","mode","waitingSide","coat","eat","tap","partnerArrived","holdPaws","stageUp","tapVariant","aim","rock","idleBeat","idleVariant","catch","emerge","swim","crouch","inWater"]
        for name in inputs:
            if name in ("eat","tap","partnerArrived","holdPaws","stageUp","idleBeat","catch","emerge","crouch"): self.obj("StateMachineTrigger",name=name)
            else: self.obj("StateMachineNumber",name=name,value=100 if name=="hunger" else 0)
        self.obj("StateMachineLayer",name="Pose")
        self.obj("EntryState"); self.obj("StateTransition",stateToId=3)
        self.obj("AnyState")
        # Target state indices are local to this layer: entry, any, exit, animations.
        def transition(name,conditions,duration=160):
            self.obj("StateTransition",stateToId=3+self.animations.index(name),duration=duration)
            for inp,op,val in conditions:
                if op=="fire": self.obj("TransitionTriggerCondition",inputId=inputs.index(inp))
                else: self.obj("TransitionNumberCondition",inputId=inputs.index(inp),opValue=op,value=val)
        for inp,ani in [("eat","Eat"),("partnerArrived","Look"),("holdPaws","Paws"),("stageUp","Dive"),("catch","Catch"),("emerge","Emerge"),("crouch","Crouch")]:
            transition(ani,[(inp,"fire",0)], 0 if ani in ("Catch","Eat") else 70)
        for idx,ani in enumerate(("Wiggle","Splash","Juggle","Roll")):
            transition(ani,[("tap","fire",0),("tapVariant",0,idx)],70)
        for idx,ani in enumerate(("Groom","Yawn","Polish","Stretch")):
            transition(ani,[("idleBeat","fire",0),("idleVariant",0,idx),("mode",0,0)],140)
        self.obj("ExitState")
        poses=[("Waiting",[("mode",0,1)]),("Celebrating",[("mode",0,2)]),("Sleep",[("mode",0,3)]),("Pause",[("mode",0,4)]),("Hungry",[("mode",0,0),("hunger",2,33.34)]),("Peckish",[("mode",0,0),("hunger",5,33.34),("hunger",2,66.67)]),("Float",[("mode",0,0),("hunger",5,66.67)])]
        for idx,ani in enumerate(self.animations[:self.animations.index("Awake")]):
            self.obj("AnimationState",animationId=idx)
            if ani in {name for name,_ in poses}:
                for dest,conds in poses:
                    if ani!=dest: transition(dest,conds)
            else:
                end = {"Eat":2000,"Catch":400,"Crouch":600,"Emerge":600,"Dive":400}.get(ani,1700)
                self.obj("StateTransition",stateToId=3,duration=150,flags=4,exitTime=end)
        for name,states in layers:
            self.obj("StateMachineLayer",name=name)
            self.obj("EntryState");self.obj("StateTransition",stateToId=3)
            self.obj("AnyState");self.obj("ExitState")
            for current,_,_ in states:
                self.obj("AnimationState",animationId=self.animations.index(current))
                for index,(dest,_,conditions) in enumerate(states):
                    if dest==current: continue
                    self.obj("StateTransition",stateToId=3+index,duration=100)
                    for inp,op,value in conditions:
                        self.obj("TransitionNumberCondition",inputId=inputs.index(inp),opValue=op,value=value)
        for title, control, samples in [
            ("Gaze", "aim", [(-1, "Aim -1"), (0, "Aim 0"), (1, "Aim 1")]),
            ("Swimming", "swim", [(0, "Tail still"), (1, "Tail paddle")]),
        ]:
            self.obj("StateMachineLayer", name=title)
            self.obj("EntryState")
            self.obj("StateTransition", stateToId=3)
            self.obj("AnyState")
            self.obj("ExitState")
            self.obj("BlendState1DInput", inputId=inputs.index(control))
            for value, name in samples:
                self.obj("BlendAnimation1D", value=value, animationId=self.animations.index(name))
        OUT.mkdir(exist_ok=True)
        (OUT/f"otter-{self.stage}.riv").write_bytes(self.output)
for stage in [1,2]: Rig(stage).build()

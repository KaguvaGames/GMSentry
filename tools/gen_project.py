"""Writes the .yy files of the GMSentry demo project from what is on disk: scripts, shaders, objects (from their event files and
the list KIT below), rooms, included files and the .yyp.

    python tools/gen_project.py
"""
import json, os

import sys
ROOT = os.path.dirname(os.path.dirname(os.path.abspath(__file__)))
G = sys.argv[1] if len(sys.argv) > 1 else os.path.join(ROOT, "source", "GMSentry_gml")   # or a copy of the project

EV = {"Create_0": (0, 0), "Step_0": (3, 0), "Step_2": (3, 2), "Draw_0": (8, 0), "Draw_64": (8, 64), "CleanUp_0": (12, 0), "Other_3": (7, 3), "Other_62": (7, 62)}
ROOMS = {"rm_start": ["obj_demo"], "rm_test": ["obj_test"]}
KIT = {"GMSentry_functions": "GMSentry", "GMSentry_tools": "GMSentry", "GMSentry_reports": "GMSentry", "GMSentry_queue": "GMSentry", "obj_sentry": "GMSentry"}   # the rest is the demo
PERSISTENT = {"obj_sentry"}
DEFS = {}
GENERATED = {"GMSentry_API", "ExtensionCore_api", "ExtensionCore_exports"}


def write(path, text):
    os.makedirs(os.path.dirname(path), exist_ok=True)
    with open(path, "w", newline="\n", encoding="utf-8") as f:
        f.write(text)


def definitions(o):
    out = []
    for d in DEFS.get(o, ("", []))[1]:
        items = "".join('"%s",' % i for i in (d[3] if len(d) > 3 else []))
        out.append('\n    {"$GMObjectProperty":"v1","%%Name":"%s","filters":[],"listItems":[%s],"multiselect":false,"name":"%s","rangeEnabled":false,"rangeMax":10.0,"rangeMin":0.0,"resourceType":"GMObjectProperty","resourceVersion":"2.0","value":"%s","varType":%d,},' % (d[0], items, d[0], d[2], d[1]))
    return "".join(out) + ("\n  " if out else "")


def gen_objects():
    names = []
    for o in sorted(os.listdir(os.path.join(G, "objects"))):
        d = os.path.join(G, "objects", o)
        evs = []
        for f in sorted(os.listdir(d)):
            if not f.endswith(".gml"):
                continue
            t, n = EV[f[:-4]]
            evs.append('    {"$GMEvent":"v1","%%Name":"","collisionObjectId":null,"eventNum":%d,"eventType":%d,"isDnD":false,"name":"","resourceType":"GMEvent","resourceVersion":"2.0",},' % (n, t))
        write(os.path.join(d, o + ".yy"), '''{
  "$GMObject":"",
  "%%Name":"%s",
  "eventList":[
%s
  ],
  "managed":true,
  "name":"%s",
  "overriddenProperties":[],
  "parent":{
    "name":"%s",
    "path":"folders/%s.yy",
  },
  "parentObjectId":null,
  "persistent":%s,
  "physicsAngularDamping":0.1,
  "physicsDensity":0.5,
  "physicsFriction":0.2,
  "physicsGroup":1,
  "physicsKinematic":false,
  "physicsLinearDamping":0.1,
  "physicsObject":false,
  "physicsRestitution":0.1,
  "physicsSensor":false,
  "physicsShape":1,
  "physicsShapePoints":[],
  "physicsStartAwake":true,
  "properties":[%s],
  "resourceType":"GMObject",
  "resourceVersion":"2.0",
  "solid":false,
  "spriteId":null,
  "spriteMaskId":null,
  %s"visible":true,
}''' % (o, "\n".join(evs), o, KIT.get(o, "Objects"), KIT.get(o, "Demo/Objects"), "true" if o in PERSISTENT else "false", definitions(o), '"tags":["%s",],\n  ' % DEFS[o][0] if o in DEFS else ""))
        names.append(o)
    return names


def gen_rooms():
    view = '    {"hborder":32,"hport":720,"hspeed":-1,"hview":720,"inherit":false,"objectId":null,"vborder":32,"visible":false,"vspeed":-1,"wport":1280,"wview":1280,"xport":0,"xview":0,"yport":0,"yview":0,},'
    for r, insts in ROOMS.items():
        tag = r.upper()
        names = ["inst_%s_%d" % (tag, i) for i in range(len(insts))]
        order = "\n".join('    {"name":"%s","path":"rooms/%s/%s.yy",},' % (n, r, r) for n in names)
        il = "\n".join('        {"$GMRInstance":"v4","%%Name":"%s","colour":4294967295,"frozen":false,"hasCreationCode":false,"ignore":false,"imageIndex":0,"imageSpeed":1.0,"inheritCode":false,"inheritedItemId":null,"inheritItemSettings":false,"isDnd":false,"name":"%s","objectId":{"name":"%s","path":"objects/%s/%s.yy",},"properties":[],"resourceType":"GMRInstance","resourceVersion":"2.0","rotation":0.0,"scaleX":1.0,"scaleY":1.0,"x":0.0,"y":0.0,},' % (n, n, o, o, o) for n, o in zip(names, insts))
        write(os.path.join(G, "rooms", r, r + ".yy"), '''{
  "$GMRoom":"v1",
  "%%Name":"%s",
  "creationCodeFile":"",
  "inheritCode":false,
  "inheritCreationOrder":false,
  "inheritLayers":false,
  "instanceCreationOrder":[
%s
  ],
  "isDnd":false,
  "layers":[
    {"$GMRInstanceLayer":"","%%Name":"Instances","depth":0,"effectEnabled":true,"effectType":null,"gridX":32,"gridY":32,"hierarchyFrozen":false,"inheritLayerDepth":false,"inheritLayerSettings":false,"inheritSubLayers":true,"inheritVisibility":true,"instances":[
%s
      ],"layers":[],"name":"Instances","properties":[],"resourceType":"GMRInstanceLayer","resourceVersion":"2.0","userdefinedDepth":false,"visible":true,},
    {"$GMRBackgroundLayer":"","%%Name":"Background","animationFPS":30.0,"animationSpeedType":0,"colour":4280295456,"depth":100,"effectEnabled":true,"effectType":null,"gridX":32,"gridY":32,"hierarchyFrozen":false,"hspeed":0.0,"htiled":false,"inheritLayerDepth":false,"inheritLayerSettings":false,"inheritSubLayers":true,"inheritVisibility":true,"layers":[],"name":"Background","properties":[],"resourceType":"GMRBackgroundLayer","resourceVersion":"2.0","spriteId":null,"stretch":false,"userdefinedAnimFPS":false,"userdefinedDepth":false,"visible":true,"vspeed":0.0,"vtiled":false,"x":0,"y":0,},
  ],
  "name":"%s",
  "parent":{
    "name":"Rooms",
    "path":"folders/Demo/Rooms.yy",
  },
  "parentRoom":null,
  "physicsSettings":{
    "inheritPhysicsSettings":false,
    "PhysicsWorld":false,
    "PhysicsWorldGravityX":0.0,
    "PhysicsWorldGravityY":10.0,
    "PhysicsWorldPixToMetres":0.1,
  },
  "resourceType":"GMRoom",
  "resourceVersion":"2.0",
  "roomSettings":{
    "Height":720,
    "inheritRoomSettings":false,
    "persistent":false,
    "Width":1280,
  },
  "sequenceId":null,
  "views":[
%s
  ],
  "viewSettings":{
    "clearDisplayBuffer":true,
    "clearViewBackground":false,
    "enableViews":false,
    "inheritViewSettings":false,
  },
  "volume":1.0,
}''' % (r, order, il, r, "\n".join([view] * 8)))
    return list(ROOMS)


def gen_scripts():
    names = []
    for s in sorted(os.listdir(os.path.join(G, "scripts"))):
        if not os.path.exists(os.path.join(G, "scripts", s, s + ".gml")):
            continue
        if s in GENERATED:      # written by extgen and by YoYo's ExtensionCore, with their .yy files
            names.append(s)
            continue
        folder = (KIT[s], "folders/%s.yy" % KIT[s]) if s in KIT else ("Scripts", "folders/Demo/Scripts.yy")
        write(os.path.join(G, "scripts", s, s + ".yy"), '''{
  "$GMScript":"v1",
  "%%Name":"%s",
  "isCompatibility":false,
  "isDnD":false,
  "name":"%s",
  "parent":{"name":"%s","path":"%s",},
  "resourceType":"GMScript",
  "resourceVersion":"2.0",
}''' % (s, s, folder[0], folder[1]))
        names.append(s)
    return names


def main():
    objs = gen_objects()
    rooms = gen_rooms()
    scripts = gen_scripts()
    res = [(e, "extensions/%s/%s.yy" % (e, e)) for e in ("ExtensionCore", "GMSentry")]
    res += [(s, "scripts/%s/%s.yy" % (s, s)) for s in scripts]
    res += [(o, "objects/%s/%s.yy" % (o, o)) for o in objs]
    res += [(r, "rooms/%s/%s.yy" % (r, r)) for r in rooms]
    res += [("fnt_ui", "fonts/fnt_ui/fnt_ui.yy")]
    inc = []
    dd = os.path.join(G, "datafiles")
    for base, _dirs, files in os.walk(dd):
        for f in sorted(files):
            rel = os.path.relpath(base, G).replace("\\", "/")
            inc.append((f, rel))
    inc.sort(key=lambda x: (x[1], x[0]))
    folders = [("GMSentry", "folders/GMSentry.yy"), ("ExtensionCore", "folders/ExtensionCore.yy"), ("Demo", "folders/Demo.yy"),
               ("Objects", "folders/Demo/Objects.yy"), ("Rooms", "folders/Demo/Rooms.yy"), ("Scripts", "folders/Demo/Scripts.yy"),
               ]
    yyp = '''{
  "$GMProject":"v1",
  "%%Name":"GMSentry",
  "AudioGroups":[
    {"$GMAudioGroup":"v1","%%Name":"audiogroup_default","exportDir":"","name":"audiogroup_default","resourceType":"GMAudioGroup","resourceVersion":"2.0","targets":-1,},
  ],
  "configs":{"children":[],"name":"Default",},
  "defaultScriptType":0,
  "Folders":[
%s
  ],
  "ForcedPrefabProjectReferences":[],
  "IncludedFiles":[
%s
  ],
  "isEcma":false,
  "LibraryEmitters":[],
  "MetaData":{
    "IDEVersion":"2024.14.4.222",
  },
  "name":"GMSentry",
  "resources":[
%s
  ],
  "resourceType":"GMProject",
  "resourceVersion":"2.0",
  "RoomOrderNodes":[
%s
  ],
  "templateType":"game",
  "TextureGroups":[
    {"$GMTextureGroup":"","%%Name":"Default","autocrop":true,"border":2,"compressFormat":"bz2","customOptions":"","directory":"","groupParent":null,"isScaled":true,"loadType":"default","mipsToGenerate":0,"name":"Default","resourceType":"GMTextureGroup","resourceVersion":"2.0","targets":-1,},
  ],
}''' % ("\n".join('    {"$GMFolder":"","%%Name":"%s","folderPath":"%s","name":"%s","resourceType":"GMFolder","resourceVersion":"2.0",},' % (n, p, n) for n, p in folders),
        "\n".join('    {"$GMIncludedFile":"","%%Name":"%s","CopyToMask":-1,"filePath":"%s","name":"%s","resourceType":"GMIncludedFile","resourceVersion":"2.0",},' % (f, p, f) for f, p in inc),
        "\n".join('    {"id":{"name":"%s","path":"%s",},},' % (n, p) for n, p in res),
        "\n".join('    {"roomId":{"name":"%s","path":"rooms/%s/%s.yy",},},' % (r, r, r) for r in rooms))
    write(os.path.join(G, "GMSentry.yyp"), yyp)
    print("ok: %d resources, %d included files" % (len(res), len(inc)))


if __name__ == "__main__":
    main()

# Runs automatically when the Unreal Editor opens this project (Python Editor Script Plugin).
# Imports the PBR photo textures from SourceArt/Textures (Poly Haven, CC0) and builds the airport materials in
# /Game/ATC/Materials: ground (grass, concrete, asphalt, runway), paint, procedural facades (windows, glass curtain
# walls, corrugated metal, brick, concrete), roofs, details, glass, lights and cars.
# It only does work when the materials are missing or this script's VERSION changed.
# Run it again by hand from the Output Log (Python):  import init_unreal; init_unreal.build(force=True)
import os
import traceback

import unreal

VERSION = "2"
ROOT = "/Game/ATC"
TEX = ROOT + "/Textures"
MAT = ROOT + "/Materials"

MEL = unreal.MaterialEditingLibrary
EAL = unreal.EditorAssetLibrary
MP = unreal.MaterialProperty


def _tools():
    return unreal.AssetToolsHelpers.get_asset_tools()


def _marker():
    return os.path.join(unreal.Paths.convert_relative_path_to_full(unreal.Paths.project_saved_dir()), "ATCMaterials.version")


# ------------------------------------------------------------------ textures
def import_textures():
    src = os.path.join(unreal.Paths.convert_relative_path_to_full(unreal.Paths.project_dir()), "SourceArt", "Textures")
    if not os.path.isdir(src):
        unreal.log_warning("ATC: no SourceArt/Textures folder - materials get no photo detail")
        return {}
    EAL.make_directory(TEX)
    tasks = []
    for set_name in sorted(os.listdir(src)):
        d = os.path.join(src, set_name)
        if not os.path.isdir(d):
            continue
        for kind in ("diff", "nor", "arm"):
            f = os.path.join(d, kind + ".jpg")
            name = "T_%s_%s" % (set_name, kind)
            if not os.path.exists(f) or EAL.does_asset_exist(TEX + "/" + name):
                continue
            t = unreal.AssetImportTask()
            t.set_editor_property("filename", f)
            t.set_editor_property("destination_path", TEX)
            t.set_editor_property("destination_name", name)
            t.set_editor_property("automated", True)
            t.set_editor_property("replace_existing", True)
            t.set_editor_property("save", False)
            tasks.append((t, kind))
    if tasks:
        _tools().import_asset_tasks([t for t, _ in tasks])
        for t, kind in tasks:
            for p in t.get_editor_property("imported_object_paths"):
                tex = unreal.load_asset(p)
                if not tex:
                    continue
                if kind == "nor":
                    tex.set_editor_property("srgb", False)
                    tex.set_editor_property("compression_settings", unreal.TextureCompressionSettings.TC_NORMALMAP)
                    tex.set_editor_property("flip_green_channel", True)   # Poly Haven normals are OpenGL style
                elif kind == "arm":
                    tex.set_editor_property("srgb", False)
                    tex.set_editor_property("compression_settings", unreal.TextureCompressionSettings.TC_MASKS)
                EAL.save_loaded_asset(tex)
    out = {}
    for set_name in sorted(os.listdir(src)):
        for kind in ("diff", "nor", "arm"):
            path = "%s/T_%s_%s" % (TEX, set_name, kind)
            if EAL.does_asset_exist(path):
                out[(set_name, kind)] = unreal.load_asset(path)
    return out


# ------------------------------------------------------------------ graph helpers
def material(name):
    path = MAT + "/" + name
    if EAL.does_asset_exist(path):
        m = unreal.load_asset(path)
        MEL.delete_all_material_expressions(m)
    else:
        m = _tools().create_asset(name, MAT, unreal.Material, unreal.MaterialFactoryNew())
    return m


def node(m, cls, x, y, **props):
    e = MEL.create_material_expression(m, cls, x, y)
    for k, v in props.items():
        e.set_editor_property(k, v)
    return e


def link(a, a_out, b, b_in):
    MEL.connect_material_expressions(a, a_out, b, b_in)


def out(m, a, a_out, prop):
    MEL.connect_material_property(a, a_out, prop)


def scalar(m, name, value, x, y):
    return node(m, unreal.MaterialExpressionScalarParameter, x, y, parameter_name=name, default_value=value)


def vector(m, name, rgb, x, y):
    return node(m, unreal.MaterialExpressionVectorParameter, x, y, parameter_name=name,
                default_value=unreal.LinearColor(rgb[0], rgb[1], rgb[2], 1.0))


def const(m, v, x, y):
    return node(m, unreal.MaterialExpressionConstant, x, y, r=v)


def custom(m, code, inputs, x, y, out_type=unreal.CustomMaterialOutputType.CMOT_FLOAT3, desc="ATC"):
    c = node(m, unreal.MaterialExpressionCustom, x, y)
    c.set_editor_property("code", code)
    c.set_editor_property("output_type", out_type)
    c.set_editor_property("description", desc)
    ins = []
    for name in inputs:
        ci = unreal.CustomInput()
        ci.set_editor_property("input_name", name)
        ins.append(ci)
    c.set_editor_property("inputs", ins)
    return c


def finish(m):
    MEL.recompile_material(m)
    EAL.save_loaded_asset(m)


def instance(name, parent, textures=None, scalars=None, vectors=None):
    path = MAT + "/" + name
    if EAL.does_asset_exist(path):
        mi = unreal.load_asset(path)
    else:
        mi = _tools().create_asset(name, MAT, unreal.MaterialInstanceConstant, unreal.MaterialInstanceConstantFactoryNew())
    MEL.set_material_instance_parent(mi, parent)
    for k, v in (textures or {}).items():
        if v:
            MEL.set_material_instance_texture_parameter_value(mi, k, v)
    for k, v in (scalars or {}).items():
        MEL.set_material_instance_scalar_parameter_value(mi, k, v)
    for k, v in (vectors or {}).items():
        MEL.set_material_instance_vector_parameter_value(mi, k, unreal.LinearColor(v[0], v[1], v[2], 1.0))
    MEL.update_material_instance(mi)
    EAL.save_loaded_asset(mi)
    return mi


LUM = "float3(0.333, 0.333, 0.334)"

# ------------------------------------------------------------------ ground / pavement master
PBR_BASE = """
float3 v = lerp(float3(1, 1, 1), pow(max(vc.rgb, 0.0001), 2.2), k.r);
float mac = 0.72 + 0.6 * dot(m.rgb, %s);
return d.rgb * tint.rgb * v * mac;
""" % LUM
PBR_NORMAL = "return normalize(lerp(float3(0, 0, 1), n.rgb, s.r));"


def build_pbr(tex):
    m = material("M_ATC_Pbr")
    default_d = tex.get(("concrete_pavement", "diff"))
    default_n = tex.get(("concrete_pavement", "nor"))
    default_a = tex.get(("concrete_pavement", "arm"))
    tc = node(m, unreal.MaterialExpressionTextureCoordinate, -1400, 0, coordinate_index=0)
    sc = scalar(m, "Scale", 4.0, -1400, 120)
    uv = node(m, unreal.MaterialExpressionDivide, -1200, 0)
    link(tc, "", uv, "A")
    link(sc, "", uv, "B")
    macro_uv = node(m, unreal.MaterialExpressionMultiply, -1200, 200, const_b=0.071)
    link(uv, "", macro_uv, "A")
    d = node(m, unreal.MaterialExpressionTextureSampleParameter2D, -900, -200, parameter_name="Diff")
    mac = node(m, unreal.MaterialExpressionTextureSampleParameter2D, -900, 200, parameter_name="Diff")
    n = node(m, unreal.MaterialExpressionTextureSampleParameter2D, -900, 500, parameter_name="Nor",
             sampler_type=unreal.MaterialSamplerType.SAMPLERTYPE_NORMAL)
    a = node(m, unreal.MaterialExpressionTextureSampleParameter2D, -900, 800, parameter_name="Arm",
             sampler_type=unreal.MaterialSamplerType.SAMPLERTYPE_LINEAR_COLOR)
    if default_d:
        d.set_editor_property("texture", default_d)
        mac.set_editor_property("texture", default_d)
    if default_n:
        n.set_editor_property("texture", default_n)
    if default_a:
        a.set_editor_property("texture", default_a)
    link(uv, "", d, "UVs")
    link(macro_uv, "", mac, "UVs")
    link(uv, "", n, "UVs")
    link(uv, "", a, "UVs")
    tint = vector(m, "Tint", (1, 1, 1), -900, -400)
    vc = node(m, unreal.MaterialExpressionVertexColor, -900, -550)
    k = scalar(m, "VertexColorAmount", 0.0, -900, -650)
    base = custom(m, PBR_BASE, ["d", "m", "tint", "vc", "k"], -500, -200)
    link(d, "RGB", base, "d")
    link(mac, "RGB", base, "m")
    link(tint, "", base, "tint")
    link(vc, "", base, "vc")
    link(k, "", base, "k")
    out(m, base, "", MP.MP_BASE_COLOR)
    ns = scalar(m, "NormalStrength", 0.8, -700, 650)
    nn = custom(m, PBR_NORMAL, ["n", "s"], -500, 500)
    link(n, "RGB", nn, "n")
    link(ns, "", nn, "s")
    out(m, nn, "", MP.MP_NORMAL)
    rm = scalar(m, "RoughnessScale", 1.0, -700, 950)
    r = node(m, unreal.MaterialExpressionMultiply, -500, 850)
    link(a, "G", r, "A")
    link(rm, "", r, "B")
    out(m, r, "", MP.MP_ROUGHNESS)
    out(m, a, "R", MP.MP_AMBIENT_OCCLUSION)
    finish(m)
    return m


def build_paint():
    m = material("M_ATC_Paint")
    c = vector(m, "Color", (0.8, 0.8, 0.78), -400, 0)
    out(m, c, "", MP.MP_BASE_COLOR)
    out(m, scalar(m, "Roughness", 0.6, -400, 200), "", MP.MP_ROUGHNESS)
    finish(m)
    return m


# ------------------------------------------------------------------ facades
FACADE = r"""
#ifndef ATC_FACADE_DEFS
#define ATC_FACADE_DEFS
#define ATC_BAND(x, a, b, w) (smoothstep((a) - (w), (a) + (w), (x)) * (1.0 - smoothstep((b) - (w), (b) + (w), (x))))
#define ATC_H21(p) frac(sin(dot((p), float2(127.1, 311.7))) * 43758.5453)
#define ATC_VN(p) (0.5 + 0.25 * sin((p).x * 1.7 + sin((p).y * 1.3) * 2.0) + 0.25 * sin((p).y * 2.3 + sin((p).x * 0.9) * 1.7))
#endif
int style = (int)(u2.x + 0.5);
float lh = max(u2.y, 2.5);
float2 u = uv.xy;
float seed = va.r;
float3 wall = pow(max(vc.rgb, 0.0001), 2.2);
float aa = max(fwidth(u.x), fwidth(u.y)) * 1.5 + 0.004;
float far = smoothstep(0.08, 0.6, aa);
float3 alb = wall;
float rough = 0.8, metal = 0.0, glass = 0.0, lit = 0.0;
float grime = ATC_VN(float2(u.x * 0.15 + seed * 37.0, u.y * 0.6));
float floorDirt = 1.0 - 0.18 * (1.0 - smoothstep(0.0, 1.2, u.y));
float3 tPl = Texture2DSample(plasterTex, plasterTexSampler, u / 2.5).rgb;
float3 tBr = Texture2DSample(brickTex, brickTexSampler, u / 1.6).rgb;
float3 tMe = Texture2DSample(metalTex, metalTexSampler, u / 2.0).rgb;
float3 tCo = Texture2DSample(concTex, concTexSampler, u / 3.0).rgb;
float3 tc = wall;
float texAmt = 0.0;
if (style == 0 || style == 6)
{
	float bay = 3.1 + seed * 0.8;
	float2 c = float2(floor(u.x / bay), floor(u.y / lh));
	float2 f = float2(frac(u.x / bay), frac(u.y / lh));
	float ww = 0.17 + 0.03 * seed;
	float hi = step(0.6, u.y);
	float w = ATC_BAND(f.x, 0.5 - ww, 0.5 + ww, aa / bay) * ATC_BAND(f.y, 0.33, 0.78, aa / lh) * hi;
	float frame = ATC_BAND(f.x, 0.5 - ww - 0.025, 0.5 + ww + 0.025, aa / bay) * ATC_BAND(f.y, 0.30, 0.81, aa / lh) * hi - w;
	float sill = ATC_BAND(f.x, 0.5 - ww - 0.05, 0.5 + ww + 0.05, aa / bay) * ATC_BAND(f.y, 0.28, 0.31, aa / lh) * hi;
	float crs = (1.0 - ATC_BAND(f.x, 0.49, 0.51, aa / bay)) * (1.0 - ATC_BAND(f.y, 0.62, 0.64, aa / lh));
	frame += w * (1.0 - crs) * (1.0 - far);
	w *= lerp(crs, 1.0, far);
	if (style == 6)
	{
		float row = floor(u.y / 0.075);
		float sh = fmod(abs(row), 2.0) * 0.11;
		float bx = frac((u.x + sh) / 0.225);
		float by = frac(u.y / 0.075);
		float mortar = (1.0 - ATC_BAND(bx, 0.04, 0.96, 0.02)) + (1.0 - ATC_BAND(by, 0.1, 0.9, 0.05));
		float br = ATC_H21(float2(floor((u.x + sh) / 0.225), row));
		alb = lerp(wall * (0.82 + 0.3 * br), float3(0.48, 0.45, 0.40), saturate(mortar) * (1.0 - far));
		alb = lerp(alb, wall, far * 0.5);
		tc = tBr * (0.75 + 0.5 * dot(wall, LUMW));
		texAmt = 0.9;
	}
	else
	{
		alb = wall * (0.92 + 0.08 * ATC_VN(u * 0.7)) * (0.96 + 0.04 * grime);
		tc = wall * tPl / max(dot(tPl, LUMW), 0.05);
		texAmt = 0.75;
	}
	alb = lerp(alb, float3(0.84, 0.84, 0.81), saturate(frame + sill));
	glass = w;
	lit = step(0.58, ATC_H21(c + seed * 13.0));
}
else if (style == 1)
{
	float f = frac(u.y / lh);
	float win = ATC_BAND(f, 0.32, 0.92, aa / lh) * step(0.8, u.y);
	float mul = 1.0 - ATC_BAND(frac(u.x / 1.35), 0.04, 0.96, aa / 1.35);
	alb = wall * (0.9 + 0.1 * ATC_VN(float2(u.x * 0.3, floor(u.y / lh))));
	glass = win * (1.0 - mul * (1.0 - far));
	alb = lerp(alb, float3(0.35, 0.37, 0.39), mul * win * (1.0 - far));
	float2 c = float2(floor(u.x / 5.4), floor(u.y / lh));
	lit = step(0.55, ATC_H21(float2(floor(c.x / 3.0), c.y) + seed * 7.0));
	tc = wall * tCo / max(dot(tCo, LUMW), 0.05);
	texAmt = 0.5;
}
else if (style == 2)
{
	float fx = frac(u.x / 1.5);
	float fy = frac(u.y / lh);
	float mul = 1.0 - ATC_BAND(fx, 0.03, 0.97, aa / 1.5);
	float tr = 1.0 - ATC_BAND(frac(u.y / (lh * 0.5)), 0.015, 0.985, aa / lh);
	float slab = ATC_BAND(fy, 0.0, 0.07, aa / lh);
	float frm = saturate(mul + tr * 0.8) * (1.0 - far * 0.7);
	glass = (1.0 - frm) * (1.0 - slab);
	alb = lerp(float3(0.58, 0.60, 0.63), float3(0.035, 0.04, 0.045), slab);
	float2 cell = float2(floor(u.x / 9.0), floor(u.y / lh));
	float bayv = ATC_H21(cell + seed);
	float ceilL = ATC_BAND(fy, 0.82, 0.90, aa / lh) * (0.6 + 0.4 * step(0.5, frac(u.x / 1.8)));
	lit = (0.18 + 0.9 * ceilL) * lerp(0.25, 1.0, step(0.3, bayv)) * (0.7 + 0.3 * bayv);
	metal = frm * 0.6;
}
else if (style == 3)
{
	float rib = sin(u.x / 0.25 * 6.2832);
	alb = wall * (0.92 + 0.06 * rib * (1.0 - far)) * (0.93 + 0.07 * grime);
	float cellw = 16.0;
	float cid = floor(u.x / cellw);
	float fx = frac(u.x / cellw);
	float door = step(0.62, ATC_H21(float2(cid, seed * 9.0))) * ATC_BAND(fx, 0.25, 0.72, aa / cellw) * ATC_BAND(u.y, 0.0, 4.8, aa);
	float slats = 0.85 + 0.15 * step(0.5, frac(u.y / 0.12));
	alb = lerp(alb, float3(0.27, 0.29, 0.31) * lerp(slats, 1.0, far), door);
	float strip = ATC_BAND(u.y, 5.6, 6.6, aa) * ATC_BAND(frac(u.x / 4.0), 0.08, 0.92, aa / 4.0) * step(0.5, ATC_H21(float2(seed, 3.0)));
	glass = strip;
	metal = 0.25 * (1.0 - door);
	rough = 0.55;
	lit = 0.6 * step(0.5, ATC_H21(float2(cid, 2.0)));
	tc = wall * (0.55 + 0.45 * tMe / max(dot(tMe, LUMW), 0.05));
	texAmt = 0.75;
}
else if (style == 4)
{
	float px = frac(u.x / 2.5);
	float py = frac(u.y / 1.25);
	float joint = (1.0 - ATC_BAND(px, 0.01, 0.99, aa / 2.5)) + (1.0 - ATC_BAND(py, 0.01, 0.99, aa / 1.25));
	alb = wall * (0.88 + 0.12 * ATC_VN(u * 1.3) + 0.05 * ATC_H21(floor(u / float2(2.5, 1.25)))) * (1.0 - 0.12 * saturate(joint) * (1.0 - far));
	alb *= 0.92 + 0.08 * grime;
	rough = 0.9;
	tc = wall * tCo / max(dot(tCo, LUMW), 0.05);
	texAmt = 0.75;
}
else
{
	float lx = frac(u.x / 7.0);
	float seam = 1.0 - ATC_BAND(lx, 0.01, 0.99, aa / 7.0);
	float st = 1.0 - ATC_BAND(frac(u.y / 2.4), 0.03, 0.97, aa / 2.4);
	float top = u2.y;
	float win = ATC_BAND(u.y, top * 0.72, top * 0.82, aa) * ATC_BAND(frac(u.x / 1.75), 0.08, 0.92, aa / 1.75);
	alb = wall * (0.86 + 0.08 * ATC_VN(float2(floor(u.x / 7.0), 0.0) * 3.0)) * (1.0 - 0.25 * seam * (1.0 - far)) * (1.0 - 0.08 * st * (1.0 - far));
	glass = win;
	metal = 0.35;
	rough = 0.5;
	lit = 0.8;
	tc = wall * (0.55 + 0.45 * tMe / max(dot(tMe, LUMW), 0.05));
	texAmt = 0.75;
}
float solid = 1.0 - glass;
alb = lerp(alb, lerp(tc, alb, far), solid * texAmt);
alb *= floorDirt;
alb *= 1.0 - 0.06 * smoothstep(0.55, 0.9, ATC_VN(float2(u.x * 1.6, u.y * 0.08 + seed))) * (1.0 - far);
float3 gcol = (style == 2) ? float3(0.025, 0.04, 0.055) : float3(0.03, 0.04, 0.055);
alb = lerp(alb, gcol, glass);
float outMetal = lerp(metal, 0.9, glass);
float outRough = lerp(rough, 0.06, glass);
float3 outEmis = float3(1.0, 0.83, 0.6) * glass * lit * night.r * glow.r * ((style == 2) ? 1.3 : 1.0);
""".replace("LUMW", LUM)

ROOF = r"""
int kind = (int)(u2.x + 0.5);
float2 u = uv.xy;
float3 tint = pow(max(vc.rgb, 0.0001), 2.2);
float3 tG = Texture2DSample(gravelTex, gravelTexSampler, u / 3.0).rgb;
float3 tT = Texture2DSample(tilesTex, tilesTexSampler, u / 2.0).rgb;
float3 tM = Texture2DSample(metalTex, metalTexSampler, u / 2.5).rgb;
float3 tS = Texture2DSample(slateTex, slateTexSampler, u / 2.0).rgb;
float3 tA = Texture2DSample(asphTex, asphTexSampler, u / 4.0).rgb;
float3 t = tG;
float outRough = 0.9;
float outMetal = 0.0;
float amt = 0.85;
if (kind == 1) { t = tT; outRough = 0.75; amt = 0.8; }
else if (kind == 2) { t = tM; outRough = 0.45; outMetal = 0.5; amt = 0.6; }
else if (kind == 3) { t = tS; outRough = 0.6; amt = 0.8; }
else if (kind == 5) { t = tA; outRough = 0.85; amt = 0.9; }
float lum = max(dot(t, LUMW), 0.03);
float3 alb = tint * lerp(float3(1, 1, 1), t / lum, amt);
float n = frac(sin(dot(floor(u / 6.0), float2(12.9898, 78.233))) * 43758.5453);
alb *= 0.9 + 0.12 * n;
""".replace("LUMW", LUM)


def build_facade(tex):
    m = material("M_ATC_Facade")
    uv = node(m, unreal.MaterialExpressionTextureCoordinate, -1500, -300, coordinate_index=0)
    u2 = node(m, unreal.MaterialExpressionTextureCoordinate, -1500, -150, coordinate_index=1)
    vc = node(m, unreal.MaterialExpressionVertexColor, -1500, 0)
    night = scalar(m, "Night", 0.0, -1500, 200)
    glow = scalar(m, "WindowGlow", 6.0, -1500, 300)
    objs = {}
    for i, (pin, set_name) in enumerate((("plasterTex", "white_plaster_rough_02"), ("brickTex", "brick_wall_02"),
                                         ("metalTex", "corrugated_iron_02"), ("concTex", "precast_concrete_wall"))):
        o = node(m, unreal.MaterialExpressionTextureObject, -1500, 450 + i * 150)
        t = tex.get((set_name, "diff"))
        if t:
            o.set_editor_property("texture", t)
        objs[pin] = o
    pins = ["uv", "u2", "vc", "va", "night", "glow", "plasterTex", "brickTex", "metalTex", "concTex"]

    def make(ret, out_type, y, prop):
        c = custom(m, FACADE + ret, pins, -700, y, out_type, "Facade")
        link(uv, "", c, "uv")
        link(u2, "", c, "u2")
        link(vc, "", c, "vc")
        link(vc, "A", c, "va")
        link(night, "", c, "night")
        link(glow, "", c, "glow")
        for pin, o in objs.items():
            link(o, "", c, pin)
        out(m, c, "", prop)

    F1 = unreal.CustomMaterialOutputType.CMOT_FLOAT1
    F3 = unreal.CustomMaterialOutputType.CMOT_FLOAT3
    make("return alb;", F3, -300, MP.MP_BASE_COLOR)
    make("return outMetal;", F1, 0, MP.MP_METALLIC)
    make("return outRough;", F1, 300, MP.MP_ROUGHNESS)
    make("return outEmis;", F3, 600, MP.MP_EMISSIVE_COLOR)
    finish(m)
    return m


def build_roof(tex):
    m = material("M_ATC_Roof")
    uv = node(m, unreal.MaterialExpressionTextureCoordinate, -1500, -300, coordinate_index=0)
    u2 = node(m, unreal.MaterialExpressionTextureCoordinate, -1500, -150, coordinate_index=1)
    vc = node(m, unreal.MaterialExpressionVertexColor, -1500, 0)
    objs = {}
    for i, (pin, set_name) in enumerate((("gravelTex", "tarred_gravel"), ("tilesTex", "clay_roof_tiles_02"), ("metalTex", "corrugated_iron_02"),
                                         ("slateTex", "roof_slates_02"), ("asphTex", "clean_asphalt"))):
        o = node(m, unreal.MaterialExpressionTextureObject, -1500, 200 + i * 150)
        t = tex.get((set_name, "diff"))
        if t:
            o.set_editor_property("texture", t)
        objs[pin] = o
    pins = ["uv", "u2", "vc", "gravelTex", "tilesTex", "metalTex", "slateTex", "asphTex"]

    def make(ret, out_type, y, prop):
        c = custom(m, ROOF + ret, pins, -700, y, out_type, "Roof")
        link(uv, "", c, "uv")
        link(u2, "", c, "u2")
        link(vc, "", c, "vc")
        for pin, o in objs.items():
            link(o, "", c, pin)
        out(m, c, "", prop)

    make("return alb;", unreal.CustomMaterialOutputType.CMOT_FLOAT3, -200, MP.MP_BASE_COLOR)
    make("return outMetal;", unreal.CustomMaterialOutputType.CMOT_FLOAT1, 100, MP.MP_METALLIC)
    make("return outRough;", unreal.CustomMaterialOutputType.CMOT_FLOAT1, 400, MP.MP_ROUGHNESS)
    finish(m)
    return m


# ------------------------------------------------------------------ simple materials
def build_vertex_colour(name, metal, rough, emissive=None, two_sided=False, glass=False):
    m = material(name)
    m.set_editor_property("two_sided", two_sided)
    vc = node(m, unreal.MaterialExpressionVertexColor, -900, 0)
    code = "return pow(max(vc.rgb, 0.0001), 2.2)%s;" % (" * 0.6" if glass else "")
    base = custom(m, code, ["vc"], -500, 0, desc="sRGB vertex colour")
    link(vc, "", base, "vc")
    out(m, base, "", MP.MP_BASE_COLOR)
    out(m, const(m, metal, -500, 200), "", MP.MP_METALLIC)
    out(m, const(m, rough, -500, 300), "", MP.MP_ROUGHNESS)
    if emissive:
        night = scalar(m, "Night", 0.0, -900, 450)
        e = custom(m, "return float3(%f, %f, %f) * night.r;" % emissive, ["night"], -500, 450, desc="night glow")
        link(night, "", e, "night")
        out(m, e, "", MP.MP_EMISSIVE_COLOR)
    finish(m)
    return m


def build_tower_glass():
    # clear, slightly tinted glass of the tower cab: the controller looks out through it
    m = material("M_ATC_TowerGlass")
    m.set_editor_property("blend_mode", unreal.BlendMode.BLEND_TRANSLUCENT)
    m.set_editor_property("two_sided", True)
    m.set_editor_property("translucency_lighting_mode", unreal.TranslucencyLightingMode.TLM_SURFACE_FORWARD_SHADING)
    out(m, vector(m, "Tint", (0.06, 0.09, 0.1), -500, 0), "", MP.MP_BASE_COLOR)
    out(m, scalar(m, "Opacity", 0.1, -500, 150), "", MP.MP_OPACITY)
    out(m, const(m, 0.04, -500, 250), "", MP.MP_ROUGHNESS)
    out(m, const(m, 0.0, -500, 350), "", MP.MP_METALLIC)
    out(m, const(m, 0.6, -500, 450), "", MP.MP_SPECULAR)
    finish(m)
    return m


def build_lamp():
    m = material("M_ATC_Lamp")
    m.set_editor_property("shading_model", unreal.MaterialShadingModel.MSM_UNLIT)
    m.set_editor_property("used_with_instanced_static_meshes", True)
    r = node(m, unreal.MaterialExpressionPerInstanceCustomData, -900, 0, data_index=0)
    g = node(m, unreal.MaterialExpressionPerInstanceCustomData, -900, 120, data_index=1)
    b = node(m, unreal.MaterialExpressionPerInstanceCustomData, -900, 240, data_index=2)
    night = scalar(m, "Night", 0.0, -900, 400)
    e = custom(m, "return float3(r.r, g.r, b.r) * (1.5 + 80.0 * night.r * night.r);", ["r", "g", "b", "night"], -500, 0, desc="lamp")
    link(r, "", e, "r")
    link(g, "", e, "g")
    link(b, "", e, "b")
    link(night, "", e, "night")
    out(m, e, "", MP.MP_EMISSIVE_COLOR)
    finish(m)
    return m


def build_instanced():
    m = material("M_ATC_Instanced")
    m.set_editor_property("used_with_instanced_static_meshes", True)
    r = node(m, unreal.MaterialExpressionPerInstanceCustomData, -900, 0, data_index=0)
    g = node(m, unreal.MaterialExpressionPerInstanceCustomData, -900, 120, data_index=1)
    b = node(m, unreal.MaterialExpressionPerInstanceCustomData, -900, 240, data_index=2)
    base = custom(m, "return pow(max(float3(r.r, g.r, b.r), 0.0001), 2.2);", ["r", "g", "b"], -500, 0, desc="car paint")
    link(r, "", base, "r")
    link(g, "", base, "g")
    link(b, "", base, "b")
    out(m, base, "", MP.MP_BASE_COLOR)
    out(m, const(m, 0.6, -500, 200), "", MP.MP_METALLIC)
    out(m, const(m, 0.3, -500, 300), "", MP.MP_ROUGHNESS)
    finish(m)
    return m


# ------------------------------------------------------------------ main
def build(force=False):
    if not force and os.path.exists(_marker()):
        with open(_marker()) as f:
            if f.read().strip() == VERSION and EAL.does_asset_exist(MAT + "/M_ATC_Facade"):
                return
    unreal.log("ATC: building airport materials...")
    EAL.make_directory(MAT)
    tex = import_textures()
    T = lambda s, k: tex.get((s, k))
    pbr = build_pbr(tex)

    def ground(name, set_name, scale, tint, rough=1.0, normal=0.8):
        instance(name, pbr, {"Diff": T(set_name, "diff"), "Nor": T(set_name, "nor"), "Arm": T(set_name, "arm")},
                 {"Scale": scale, "RoughnessScale": rough, "NormalStrength": normal}, {"Tint": tint})

    ground("MI_ATC_Grass", "sparse_grass", 5.0, (0.8, 0.95, 0.7), 1.0, 0.6)
    ground("MI_ATC_Concrete", "concrete_pavement", 6.0, (1.0, 1.0, 0.97))
    ground("MI_ATC_Asphalt", "clean_asphalt", 4.0, (0.85, 0.85, 0.87))
    ground("MI_ATC_Runway", "clean_asphalt", 4.0, (0.62, 0.62, 0.64), 0.95)
    paint = build_paint()
    instance("MI_ATC_PaintWhite", paint, vectors={"Color": (0.75, 0.75, 0.72)})
    instance("MI_ATC_PaintYellow", paint, vectors={"Color": (0.78, 0.48, 0.03)})
    build_facade(tex)
    build_roof(tex)
    build_vertex_colour("M_ATC_Detail", 0.15, 0.55)
    build_vertex_colour("M_ATC_Glass", 0.95, 0.05, emissive=(1.2, 1.0, 0.75), two_sided=False, glass=True)
    build_tower_glass()
    build_vertex_colour("M_ATC_Glow", 0.2, 0.5, emissive=(40.0, 36.0, 30.0))
    build_lamp()
    build_instanced()
    with open(_marker(), "w") as f:
        f.write(VERSION)
    unreal.log("ATC: airport materials ready in " + MAT)


_tick = None


def _on_tick(_dt):
    global _tick
    unreal.unregister_slate_post_tick_callback(_tick)
    try:
        build()
    except Exception:
        unreal.log_error("ATC: building materials failed:\n" + traceback.format_exc())


# wait until the editor is up, then build once
_tick = unreal.register_slate_post_tick_callback(_on_tick)

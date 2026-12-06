"""Kulisse v5 – Säule, Elemente und Fuß mit 8-mm-Magnet-Pogo-Steckern (2-polig).
SDF + Marching Cubes, alle Maße in mm. VORLÄUFIG: Steckermaße sind geschätzt
und werden nach der Lieferung (3.12.) nachgemessen -> nur die Parameter oben ändern.

Modell-Koordinaten:
  x = nach rechts (Säulenmitte x = 0, Handy rechts davon)
  y = nach hinten (Vorderseite der Säule y = 0, Elemente liegen davor, y < 0)
  z = nach oben (Oberseite Fuß z = 0)
Exportiert wird jeweils in Druck-Lage (siehe Kommentare bei EXPORT).
"""
import os, struct
import numpy as np
from skimage import measure

# ---------------- Parameter: Stecker (nachmessen!) ----------------
CON_D   = 8.0     # Durchmesser Stecker/Buchse (laut Angebot)
FIT     = 0.15    # Spiel Prusa, Bohrung = CON_D + FIT
MALE_L  = 6.5     # Länge Stecker (mit Federpin) ohne Pins hinten   [schätzen -> messen]
FEM_L   = 6.5     # Länge Buchse ohne Pins hinten                   [schätzen -> messen]
REAR_D  = 7.0     # Loch hinter der Tasche für Pins/Lasche (Anschlag-Ring)
# ---------------- Parameter: Säule ----------------
COL_W, COL_D = 12.0, 16.0          # Breite von vorne, Tiefe (inkl. Rückdeckel 2 mm)
COL_H   = 165.0                    # sichtbare Höhe über dem Fuß
TENON_L = 25.0                     # Zapfen im Fuß
COVER_T = 2.0                      # Rückdeckel
PLACES  = [20.5, 34.5, 48.5, 62.5, 76.5, 90.5, 104.5, 157.0]   # P1..P7, Jetzt (Mitte Stecker)
CH_W    = 8.0                      # Kabelkanal Breite
CH_Y0   = MALE_L + 1.0             # Kanal beginnt hinter dem Anschlag-Ring
# ---------------- Parameter: Element ----------------
EL_H    = 11.0                     # Höhe (Stecker Ø 8 braucht ~ 10-11 mm)
EL_X0, EL_X1 = -24.0, 7.75         # links / rechts (Säule x = ±6)
EL_FRONT = -(FEM_L + 1.0 + 3.5 + 1.5)   # Buchse + Ring + Widerstandsraum + Wand = -12.5
EL_BACK  = 8.0                     # wie weit die Kerbe die Säule umgreift
NOTCH_CLR = 0.25
# ---------------- Parameter: Fuß + Handy ----------------
PHONE_W, PHONE_T = 77.0, 11.0      # Handy mit Hülle (Annahme <= 152 x 77 x 11)
SLOT_X0  = 9.0                     # linker Rand Handy (Säule bis x = 6, Elemente bis 7,75)
SLOT_Y0  = 3.0                     # Vorderseite Display 3 mm hinter der Säulenfront
SLOT_DEPTH = 18.0
BASE = dict(x0=-30.0, x1=SLOT_X0 + PHONE_W + 1.5 + 7.5, y0=-16.0, y1=50.0, h=30.0)

RP = (CON_D + FIT) / 2

# ---------------- SDF-Bausteine ----------------
def box(px, py, pz, x0, x1, y0, y1, z0, z1):
    return np.maximum.reduce([x0-px, px-x1, y0-py, py-y1, z0-pz, pz-z1])
def slab(p, a, b):
    return np.maximum(a-p, p-b)
def rrect(px, py, x0, x1, y0, y1, r):
    cx, cy, hx, hy = (x0+x1)/2, (y0+y1)/2, (x1-x0)/2, (y1-y0)/2
    qx, qy = np.abs(px-cx)-(hx-r), np.abs(py-cy)-(hy-r)
    return np.hypot(np.maximum(qx, 0), np.maximum(qy, 0)) + np.minimum(np.maximum(qx, qy), 0) - r
def extrude_round(d2, pz, z0, z1, re):
    dz = np.abs(pz-(z0+z1)/2) - (z1-z0)/2
    a, b = d2+re, dz+re
    return np.hypot(np.maximum(a, 0), np.maximum(b, 0)) + np.minimum(np.maximum(a, b), 0) - re
def cyl_y(px, py, pz, cx, cz, r, y0, y1):
    return np.maximum(np.hypot(px-cx, pz-cz)-r, slab(py, y0, y1))
def cyl_z(px, py, pz, cx, cy, r, z0, z1):
    return np.maximum(np.hypot(px-cx, py-cy)-r, slab(pz, z0, z1))

# ---------------- Säule ----------------
def column_cuts(x, y, z, places, diam=None):
    cuts = box(x, y, z, -CH_W/2, CH_W/2, CH_Y0, COL_D, -TENON_L-1, max(places)+RP+1.5)
    for i, h in enumerate(places):
        r = RP if diam is None else diam[i]/2
        cuts = np.minimum(cuts, cyl_y(x, y, z, 0, h, r, -1, MALE_L))
        cuts = np.minimum(cuts, cyl_y(x, y, z, 0, h, REAR_D/2, MALE_L-0.1, CH_Y0+0.5))
        cone = np.maximum(np.hypot(x, z-h) - (r+0.5+0.0 - y), slab(y, -1, 0.5))   # Fase 0,5 mm
        cuts = np.minimum(cuts, cone)
    return cuts

def column_body(x, y, z, places=PLACES, top=COL_H, bottom=-TENON_L, diam=None, tenon=True):
    back = COL_D - COVER_T
    upper = np.maximum(rrect(x, y, -COL_W/2, COL_W/2, 0, COL_D, 1.5), slab(z, 0, top))
    upper = np.maximum(upper, y-back)
    if tenon:
        ten = np.maximum(rrect(x, y, -COL_W/2+1, COL_W/2-1, 1, back, 1.0), slab(z, bottom, 0.01))
        solid = np.minimum(upper, ten)
    else:
        solid = np.maximum(rrect(x, y, -COL_W/2, COL_W/2, 0, COL_D, 1.5), np.maximum(slab(z, bottom, top), y-back))
    return np.maximum(solid, -column_cuts(x, y, z, places, diam))

def column_cover(x, y, z):
    back = COL_D - COVER_T
    plate = np.maximum(rrect(x, y, -COL_W/2, COL_W/2, 0, COL_D, 1.5), np.maximum(slab(y, back, COL_D), slab(z, 0, COL_H)))
    rib = box(x, y, z, -CH_W/2+0.25, CH_W/2-0.25, back-1.0, back+0.01, 3, max(PLACES)+RP)
    return np.minimum(plate, rib)

# ---------------- Element ----------------
ZC = EL_H/2
CAV = dict(x0=-13.0, x1=4.0, y0=EL_FRONT+1.5, y1=-(FEM_L+1.0), z1=EL_H-1.5)
REB = dict(x0=CAV['x0']-0.6, x1=CAV['x1']+0.6, y0=CAV['y0']-0.5, y1=CAV['y1']+0.5, t=1.2)

def element(x, y, z):
    d2 = rrect(x, y, EL_X0, EL_X1, EL_FRONT, EL_BACK, 3.0)
    outer = extrude_round(d2, z, 0, EL_H, 1.0)
    w = COL_W/2 + NOTCH_CLR
    notch = box(x, y, z, -w, w, 0, EL_BACK+1, -1, EL_H+1)
    pocket = cyl_y(x, y, z, 0, ZC, RP, -FEM_L, 1)
    cone = np.maximum(np.hypot(x, z-ZC) - (RP+0.6 + y), slab(y, -0.6, 1))
    ring = cyl_y(x, y, z, 0, ZC, REAR_D/2, -FEM_L-1.1, -FEM_L+0.1)
    cav = box(x, y, z, CAV['x0'], CAV['x1'], CAV['y0'], CAV['y1'], -1, CAV['z1'])
    reb = box(x, y, z, REB['x0'], REB['x1'], REB['y0'], REB['y1'], -1, REB['t'])
    cuts = np.minimum.reduce([notch, pocket, cone, ring, cav, reb])
    return np.maximum(outer, -cuts)

def element_lid(x, y, z, dots=0):
    c = 0.12
    lid = box(x, y, z, REB['x0']+c, REB['x1']-c, REB['y0']+c, REB['y1']-c, 0, REB['t'])
    if dots:
        d = np.full(x.shape, 1e9)
        for k in range(dots):
            d = np.minimum(d, cyl_z(x, y, z, REB['x0']+2.2+k*2.4, (REB['y0']+REB['y1'])/2, 0.65, -1, 0.4))
        lid = np.maximum(lid, -d)
    return lid

# ---------------- Fuß ----------------
def base(x, y, z):
    B = BASE
    outer = extrude_round(rrect(x, y, B['x0'], B['x1'], B['y0'], B['y1'], 6), z, -B['h'], 0, 1.5)
    shell = np.maximum(outer, -box(x, y, z, B['x0']+2.5, B['x1']-2.5, B['y0']+2.5, B['y1']-2.5, -B['h']-1, -3))
    sock = box(x, y, z, -COL_W/2-1.5, COL_W/2+1.5, -1.0, COL_D-COVER_T+2.0, -TENON_L-2, 0)
    sx1 = SLOT_X0 + PHONE_W + 1.5
    frame = box(x, y, z, SLOT_X0-2, sx1+2, SLOT_Y0-2, SLOT_Y0+PHONE_T+0.8+2, -SLOT_DEPTH-2.5, 0)
    bpos = [(B['x0']+6, B['y0']+6), (B['x1']-6, B['y0']+6), (B['x0']+6, B['y1']-6), (B['x1']-6, B['y1']-6)]
    boss = np.full(x.shape, 1e9)
    for bx, by in bpos:
        boss = np.minimum(boss, cyl_z(x, y, z, bx, by, 3.6, -B['h'], -2))
    solid = np.maximum(np.minimum.reduce([shell, sock, frame, boss]), outer)
    tenon_hole = np.maximum(rrect(x, y, -COL_W/2+1-0.2, COL_W/2-1+0.2, 1-0.2, COL_D-COVER_T+0.2, 1.2), slab(z, -TENON_L-5, 1))
    slot = box(x, y, z, SLOT_X0, sx1, SLOT_Y0, SLOT_Y0+PHONE_T+0.8, -SLOT_DEPTH, 1)
    cx = (SLOT_X0+sx1)/2
    plug = box(x, y, z, cx-9, cx+9, SLOT_Y0, SLOT_Y0+PHONE_T+0.8, -SLOT_DEPTH-5, 0)   # Ladekabel / Lautsprecher
    usb = box(x, y, z, 50, 66, B['y1']-4, B['y1']+1, -B['h']+4, -B['h']+18)
    holes = np.full(x.shape, 1e9)
    for bx, by in bpos:
        holes = np.minimum(holes, cyl_z(x, y, z, bx, by, 1.3, -B['h']-1, -B['h']+14))
    cuts = np.minimum.reduce([tenon_hole, slot, plug, usb, holes])
    return np.maximum(solid, -cuts), bpos

def base_plate(x, y, z, bpos):
    B = BASE
    p = extrude_round(rrect(x, y, B['x0'], B['x1'], B['y0'], B['y1'], 6), z, 0, 3, 0.8)
    h = np.full(x.shape, 1e9)
    for bx, by in bpos:
        h = np.minimum(h, cyl_z(x, y, z, bx, by, 1.7, -1, 4))
        h = np.minimum(h, np.maximum(np.hypot(x-bx, y-by) - (1.7 + (1.6 - z)), slab(z, -1, 1.6)))  # Senkung unten
    return np.maximum(p, -h)

# ---------------- Mesh / STL ----------------
def mesh(sdf, lo, hi, h):
    lo = tuple(l+0.0137 for l in lo)
    xs = [np.arange(lo[i], hi[i]+h/2, h) for i in range(3)]
    PX, PY, PZ = np.meshgrid(*xs, indexing='ij')
    vol = sdf(PX, PY, PZ).astype(np.float32)
    del PX, PY, PZ
    verts, faces, _, _ = measure.marching_cubes(vol, 0.0, spacing=(h, h, h))
    return verts + np.array(lo), faces

def check(faces):
    e = np.sort(np.concatenate([faces[:, [0, 1]], faces[:, [1, 2]], faces[:, [2, 0]]]), axis=1)
    _, c = np.unique(e, axis=0, return_counts=True)
    return int((c != 2).sum())

def write_stl(path, verts, faces, name):
    tri = verts[faces]
    n = np.cross(tri[:, 1]-tri[:, 0], tri[:, 2]-tri[:, 0])
    n /= np.linalg.norm(n, axis=1, keepdims=True) + 1e-12
    data = np.zeros(len(faces), dtype=[('n', '<f4', 3), ('v', '<f4', (3, 3)), ('a', '<u2')])
    data['n'], data['v'] = n, tri
    with open(path, 'wb') as f:
        f.write(name.encode()[:80].ljust(80, b' '))
        f.write(struct.pack('<I', len(faces)))
        f.write(data.tobytes())
    ext = verts.max(0) - verts.min(0)
    print(f'{os.path.basename(path):38s} {len(faces):8d} Dreiecke  offen={check(faces)}  '
          f'{ext[0]:.1f} x {ext[1]:.1f} x {ext[2]:.1f} mm')

OUT = 'out_v5'
def export(which):
    os.makedirs(OUT, exist_ok=True)
    back = COL_D - COVER_T
    if 'col' in which:
        # Druck-Lage: Rückseite aufs Bett, Front oben (Taschen senkrecht = runde Löcher)
        f = lambda X, Y, Z: column_body(X, back - Z, Y)
        v, fc = mesh(f, (-6.5, -TENON_L-0.5, -0.5), (6.5, COL_H+0.5, back+0.5), 0.25)
        write_stl(f'{OUT}/Saeule_v5.stl', v, fc, 'OLT Saeule v5')
        f = lambda X, Y, Z: column_cover(X, COL_D - Z, Y)
        v, fc = mesh(f, (-6.5, -0.5, -0.5), (6.5, COL_H+0.5, COVER_T+1.5), 0.3)
        write_stl(f'{OUT}/Saeule_v5_Rueckdeckel.stl', v, fc, 'OLT Saeule v5 Rueckdeckel')
    if 'test' in which:
        # Passungstest: 42 mm Säulenstück, 3 Taschen Ø 7,95 / 8,10 / 8,25 (1 / 2 / 3 Kerben oben)
        pl, dm = [7.0, 21.0, 35.0], [7.95, 8.10, 8.25]
        def t(X, Y, Z):
            yy, zz = back - Z, Y
            s = column_body(X, yy, zz, places=pl, top=42, bottom=0, diam=dm, tenon=False)
            marks = np.full(X.shape, 1e9)
            for i, h in enumerate(pl):
                for k in range(i+1):
                    marks = np.minimum(marks, box(X, yy, zz, COL_W/2-0.6, COL_W/2+1, 2+k*2.2, 3.2+k*2.2, h-0.5, h+0.5))
            return np.maximum(s, -marks)
        v, fc = mesh(t, (-6.5, -0.5, -0.5), (6.5, 42.5, back+0.5), 0.2)
        write_stl(f'{OUT}/Passungstest_v5_Taschen_7-95_8-10_8-25.stl', v, fc, 'OLT Passungstest v5')
    if 'el' in which:
        # Druck-Lage: Vorderseite aufs Bett (Buchsen-Tasche senkrecht = rund)
        f = lambda X, Y, Z: element(X, Z + EL_FRONT, Y)
        v, fc = mesh(f, (EL_X0-0.5, -0.5, -0.5), (EL_X1+0.5, EL_H+0.5, EL_BACK-EL_FRONT+0.5), 0.15)
        write_stl(f'{OUT}/Element_v5.stl', v, fc, 'OLT Element v5')
        for k in range(1, 8):
            f = lambda X, Y, Z, k=k: element_lid(X, Y, Z, dots=k)
            v, fc = mesh(f, (REB['x0']-0.5, REB['y0']-0.5, -0.5), (REB['x1']+0.5, REB['y1']+0.5, REB["t"]+0.5), 0.1)
            write_stl(f'{OUT}/Element_v5_Deckel_E{k}.stl', v, fc, f'OLT Element v5 Deckel E{k}')
    if 'base' in which:
        B = BASE
        _, bpos = base(np.zeros(1), np.zeros(1), np.zeros(1))
        # Druck-Lage: Oberseite aufs Bett (Hohlraum nach oben offen, keine Brücken)
        f = lambda X, Y, Z: base(X, Y, -Z)[0]
        v, fc = mesh(f, (B['x0']-0.5, B['y0']-0.5, -0.5), (B['x1']+0.5, B['y1']+0.5, B['h']+0.5), 0.5)
        write_stl(f'{OUT}/Fuss_v5_mit_Handysockel.stl', v, fc, 'OLT Fuss v5')
        f = lambda X, Y, Z: base_plate(X, Y, Z, bpos)
        v, fc = mesh(f, (B['x0']-0.5, B['y0']-0.5, -0.5), (B['x1']+0.5, B['y1']+0.5, 3.5), 0.5)
        write_stl(f'{OUT}/Fuss_v5_Bodenplatte.stl', v, fc, 'OLT Fuss v5 Bodenplatte')

if __name__ == '__main__':
    import sys
    export(sys.argv[1:] or ['col', 'test', 'el', 'base'])

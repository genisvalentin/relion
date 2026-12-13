#!/usr/bin/env python3
"""
euler_sym.py -- RELION ZYZ Euler convention, matrix<->angle conversion and point
group symmetry operators, re-implemented in NumPy for the comparison tools.

Everything follows RELION's own source:

* ``Euler_angles2matrix`` / ``Euler_matrix2angles``  (src/euler.cpp)
* ``Euler_apply_transf``  ->  ``E' = L * E * R``      (src/euler.cpp)
* point-group definitions ``fill_symmetry_class`` and the subgroup closure
  ``compute_subgroup`` / ``SymList``                  (src/symmetries.cpp)
* ``rotation3DMatrix`` / ``alignWithZ``               (src/transformations.cpp)
* angular-distance metric ``HealpixSampling::calculateAngularDistance``
                                                      (src/healpix_sampling.cpp)

Two angular-distance metrics are provided, both minimised over the group:

* ``angular_distance_axes``     -- RELION's own metric: the mean over the three
  rows of the rotation matrix of arccos(dot(row_i(E1), row_i(E2'))), min over
  symmetry operators.
* ``angular_distance_geodesic`` -- the rotation angle of the relative rotation
  E1^T (L E2 R), min over symmetry operators.

Symmetry operators are returned as a list of ``(L, R)`` 3x3 rotation matrices
with the identity ``(I, I)`` first, exactly as RELION's ``R_repository`` /
``L_repository``.
"""

import math
import numpy as np

FLT_EPSILON = np.float32(np.finfo(np.float32).eps)
DEG2RAD = math.pi / 180.0
RAD2DEG = 180.0 / math.pi
# angles below this (degrees) are floating-point noise (arccos near 1) -> snap to 0
ANG_EPS_DEG = 1e-4

__all__ = [
    "euler_to_matrix", "matrix_to_euler", "euler_apply_transf",
    "rotation_matrix_axis", "align_with_z",
    "symmetry_operators", "symmetry_R_matrices",
    "angular_distance_axes", "angular_distance_geodesic",
    "rotation_angle_deg",
]


def _sgn(x):
    return 1.0 if x >= 0 else -1.0


# --------------------------------------------------------------------------- #
# Euler <-> matrix (exact port of euler.cpp)
# --------------------------------------------------------------------------- #
def euler_to_matrix(rot, tilt, psi):
    """ZYZ Euler angles (degrees) -> rotation matrix / matrices.

    Accepts scalars or 1-D arrays; returns (3,3) or (N,3,3).
    """
    rot = np.asarray(rot, dtype=np.float64)
    tilt = np.asarray(tilt, dtype=np.float64)
    psi = np.asarray(psi, dtype=np.float64)
    a = rot * DEG2RAD
    b = tilt * DEG2RAD
    g = psi * DEG2RAD
    ca, sa = np.cos(a), np.sin(a)
    cb, sb = np.cos(b), np.sin(b)
    cg, sg = np.cos(g), np.sin(g)
    cc = cb * ca
    cs = cb * sa
    sc = sb * ca
    ss = sb * sa
    m00 = cg * cc - sg * sa
    m01 = cg * cs + sg * ca
    m02 = -cg * sb
    m10 = -sg * cc - cg * sa
    m11 = -sg * cs + cg * ca
    m12 = sg * sb
    m20 = sc
    m21 = ss
    m22 = cb
    if np.ndim(m00) == 0:
        return np.array([[m00, m01, m02], [m10, m11, m12], [m20, m21, m22]],
                        dtype=np.float64)
    n = m00.shape[0]
    M = np.empty((n, 3, 3), dtype=np.float64)
    M[:, 0, 0] = m00; M[:, 0, 1] = m01; M[:, 0, 2] = m02
    M[:, 1, 0] = m10; M[:, 1, 1] = m11; M[:, 1, 2] = m12
    M[:, 2, 0] = m20; M[:, 2, 1] = m21; M[:, 2, 2] = m22
    return M


def matrix_to_euler(A):
    """Rotation matrix -> (rot, tilt, psi) in degrees (port of Euler_matrix2angles).

    ``A`` is (3,3) or (N,3,3); returns scalars or arrays.
    """
    A = np.asarray(A, dtype=np.float64)
    if A.ndim == 2:
        A = A[np.newaxis, :, :]
        squeeze = True
    else:
        squeeze = False
    a02 = A[:, 0, 2]
    a12 = A[:, 1, 2]
    a22 = A[:, 2, 2]
    a21 = A[:, 2, 1]
    a20 = A[:, 2, 0]
    a10 = A[:, 1, 0]
    a00 = A[:, 0, 0]
    abs_sb = np.sqrt(a02 * a02 + a12 * a12)
    rot = np.empty_like(abs_sb)
    tilt = np.empty_like(abs_sb)
    psi = np.empty_like(abs_sb)

    good = abs_sb > 16 * FLT_EPSILON
    # --- non-degenerate branch ---
    g = np.arctan2(a12, -a02)
    al = np.arctan2(a21, a20)
    sg = np.sin(g)
    sign_sb = np.where(np.abs(sg) < FLT_EPSILON,
                       np.sign(-a02 / np.where(np.cos(g) == 0, 1e-30, np.cos(g))),
                       np.where(sg > 0, np.sign(a12), -np.sign(a12)))
    be = np.arctan2(sign_sb * abs_sb, a22)
    # --- degenerate branch ---
    deg_pos = np.sign(a22) > 0
    g_degen = np.where(deg_pos, np.arctan2(-a10, a00), np.arctan2(a10, -a00))
    be_degen = np.where(deg_pos, 0.0, math.pi)
    rot_g = np.where(good, al, 0.0)
    tilt_g = np.where(good, be, be_degen)
    psi_g = np.where(good, g, g_degen)

    rot = rot_g * RAD2DEG
    tilt = tilt_g * RAD2DEG
    psi = psi_g * RAD2DEG
    if squeeze:
        return float(rot[0]), float(tilt[0]), float(psi[0])
    return rot, tilt, psi


# --------------------------------------------------------------------------- #
# transformations.cpp helpers
# --------------------------------------------------------------------------- #
def align_with_z(axis):
    """Port of alignWithZ (3x3)."""
    axis = np.asarray(axis, dtype=np.float64).copy()
    axis = axis / np.linalg.norm(axis)
    x, y, z = axis
    R = np.zeros((3, 3), dtype=np.float64)
    proj_mod = math.sqrt(y * y + z * z)
    if proj_mod > 1e-15:
        R[0, 0] = proj_mod
        R[0, 1] = -x * y / proj_mod
        R[0, 2] = -x * z / proj_mod
        R[1, 0] = 0.0
        R[1, 1] = z / proj_mod
        R[1, 2] = -y / proj_mod
        R[2, 0] = x
        R[2, 1] = y
        R[2, 2] = z
    else:
        R[0, 0] = 0.0
        R[0, 1] = 0.0
        R[0, 2] = -1.0 if x > 0 else 1.0
        R[1, 0] = 0.0
        R[1, 1] = 1.0
        R[1, 2] = 0.0
        R[2, 0] = 1.0 if x > 0 else -1.0
        R[2, 1] = 0.0
        R[2, 2] = 0.0
    return R


def rotation_matrix_axis(ang_deg, axis):
    """Port of rotation3DMatrix(ang, axis) (3x3)."""
    axis = np.asarray(axis, dtype=np.float64)
    A = align_with_z(axis)
    t = ang_deg * DEG2RAD
    c, s = math.cos(t), math.sin(t)
    Rz = np.array([[c, -s, 0.0], [s, c, 0.0], [0.0, 0.0, 1.0]])
    return A.T.dot(Rz).dot(A)


# --------------------------------------------------------------------------- #
# point-group symmetry
# --------------------------------------------------------------------------- #
def _fill_symmetry_class(sym):
    """Return the primitive symmetry lines (as in fill_symmetry_class)."""
    s = sym.strip()
    su = s.upper()
    lines = []
    if su in ("C1",):
        return lines                      # trivial: no operators
    if su.startswith("D") and su[1:].isdigit():
        n = int(su[1:])
        if n > 1:
            lines.append(("rot_axis", n, (0.0, 0.0, 1.0)))
        lines.append(("rot_axis", 2, (1.0, 0.0, 0.0)))
        return lines
    if su.startswith("C") and su[1:].isdigit():
        n = int(su[1:])
        if n > 1:
            lines.append(("rot_axis", n, (0.0, 0.0, 1.0)))
        return lines
    if su == "CI":
        return [("inversion",)]
    if su == "CS":
        return [("mirror_plane", (0.0, 0.0, 1.0))]
    if su.startswith("C") and su.endswith("V") and su[1:-1].isdigit():
        n = int(su[1:-1])
        return [("rot_axis", n, (0.0, 0.0, 1.0)),
                ("mirror_plane", (0.0, 1.0, 0.0))]
    if su.startswith("C") and su.endswith("H") and su[1:-1].isdigit():
        n = int(su[1:-1])
        return [("rot_axis", n, (0.0, 0.0, 1.0)),
                ("mirror_plane", (0.0, 0.0, 1.0))]
    if su.startswith("D") and su.endswith("V") and su[1:-1].isdigit():
        n = int(su[1:-1])
        return [("rot_axis", n, (0.0, 0.0, 1.0)),
                ("rot_axis", 2, (1.0, 0.0, 0.0)),
                ("mirror_plane", (1.0, 0.0, 0.0))]
    if su.startswith("D") and su.endswith("H") and su[1:-1].isdigit():
        n = int(su[1:-1])
        return [("rot_axis", n, (0.0, 0.0, 1.0)),
                ("rot_axis", 2, (1.0, 0.0, 0.0)),
                ("mirror_plane", (0.0, 0.0, 1.0))]
    raise ValueError("unsupported symmetry group %r (need C1, Cn, CI, CS, "
                     "Cnv, Cnh, Dn, Dnv, Dnh)" % sym)


def _primitive_matrices(sym):
    """Build the explicitly-listed (L,R) operators (before subgroup closure)."""
    ops = []
    for line in _fill_symmetry_class(sym):
        if line[0] == "rot_axis":
            _, fold, axis = line
            ang_incr = 360.0 / fold
            R0 = np.eye(3)
            for j in range(1, fold):
                rot_ang = j * ang_incr
                R = rotation_matrix_axis(rot_ang, axis)
                ops.append((np.eye(3), R.T))     # set_matrices(L, R.transpose())
        elif line[0] == "inversion":
            L = np.eye(3)
            L[2, 2] = -1.0
            R = -np.eye(3)
            ops.append((L, R))
        elif line[0] == "mirror_plane":
            _, axis = line
            L = np.eye(3)
            L[2, 2] = -1.0
            A = align_with_z(np.asarray(axis, dtype=np.float64))
            A = A.T
            R = A.dot(L).dot(np.linalg.inv(A))
            ops.append((np.eye(3), R))           # L reset to identity in the code
    return ops


def _close_subgroup(prim):
    """Port of SymList::compute_subgroup -- closure under (L,R) multiplication."""
    elems = [(np.eye(3), np.eye(3))]             # identity always present
    for op in prim:
        elems.append(op)
    changed = True
    while changed:
        changed = False
        cur = list(elems)
        existing = elems
        for (L1, R1) in cur:
            for (L2, R2) in cur:
                nL = L1.dot(L2)
                nR = R1.dot(R2)
                if np.allclose(nL, np.eye(3), atol=1e-8) and \
                   np.allclose(nR, np.eye(3), atol=1e-8):
                    continue
                found = False
                for (L, R) in existing:
                    if np.allclose(nL, L, atol=1e-6) and np.allclose(nR, R, atol=1e-6):
                        found = True
                        break
                if not found:
                    existing = existing + [(nL, nR)]
                    changed = True
        elems = existing
    # strip tiny numerical noise
    cleaned = []
    for (L, R) in elems:
        L = np.where(np.abs(L) < 1e-9, 0.0, L)
        R = np.where(np.abs(R) < 1e-9, 0.0, R)
        cleaned.append((L, R))
    return cleaned


def symmetry_operators(sym):
    """Return the full list of (L, R) 3x3 operators, identity first.

    Mirrors RELION's L_repository / R_repository (identity pushed first, then all
    SymList matrices), so C1 -> [(I,I)], D2 -> 4 operators, Dn -> 2n operators.
    """
    s = sym.strip().upper()
    if s in ("C1", "", "1"):
        return [(np.eye(3), np.eye(3))]
    prim = _primitive_matrices(s)
    elems = _close_subgroup(prim)
    # order: identity first, then the rest (deterministic: R lexicographic)
    identity = None
    rest = []
    for (L, R) in elems:
        if np.allclose(R, np.eye(3), atol=1e-8) and np.allclose(L, np.eye(3), atol=1e-8):
            identity = (L, R)
        else:
            rest.append((L, R))
    rest.sort(key=lambda t: tuple(np.round(t[1].ravel(), 6)))
    out = [identity if identity is not None else (np.eye(3), np.eye(3))]
    out.extend(rest)
    return out


def symmetry_R_matrices(sym):
    """Just the R parts (useful for tests)."""
    return [R for (L, R) in symmetry_operators(sym)]


def euler_apply_transf(L, R, rot, tilt, psi):
    """Port of Euler_apply_transf: E' = L * E * R, back to Euler angles."""
    E = euler_to_matrix(rot, tilt, psi)
    E2 = np.asarray(L).dot(E).dot(np.asarray(R))
    return matrix_to_euler(E2)


# --------------------------------------------------------------------------- #
# angular distances (symmetry aware)
# --------------------------------------------------------------------------- #
def rotation_angle_deg(M):
    """Geodesic angle (degrees) of a rotation matrix / stack of matrices."""
    M = np.asarray(M, dtype=np.float64)
    tr = np.trace(M, axis1=-2, axis2=-1)
    c = np.clip((tr - 1.0) / 2.0, -1.0, 1.0)
    d = np.degrees(np.arccos(c))
    return np.where(d < ANG_EPS_DEG, 0.0, d)


def angular_distance_axes(rot1, tilt1, psi1, rot2, tilt2, psi2, ops):
    """RELION ``calculateAngularDistance`` metric (min over symmetry ops).

    Scalars in, scalar degrees out.  Mean over the 3 rows of the rotation matrix
    of the angle between corresponding rows of E1 and E2' = L E2 R.
    """
    E1 = euler_to_matrix(rot1, tilt1, psi1)
    best = 3600.0
    for (L, R) in ops:
        rot2p, tilt2p, psi2p = euler_apply_transf(L, R, rot2, tilt2, psi2)
        E2 = euler_to_matrix(rot2p, tilt2p, psi2p)
        d = 0.0
        for i in range(3):
            v1 = E1[i, :]
            v2 = E2[i, :]
            d += math.degrees(math.acos(np.clip(np.dot(v1, v2), -1.0, 1.0)))
        d /= 3.0
        if d < ANG_EPS_DEG:
            d = 0.0
        if d < best:
            best = d
    return best


def angular_distance_geodesic(rot1, tilt1, psi1, rot2, tilt2, psi2, ops):
    """Rotation angle of E1^T (L E2 R), min over symmetry operators (degrees)."""
    E1 = euler_to_matrix(rot1, tilt1, psi1)
    best = 3600.0
    for (L, R) in ops:
        E2 = euler_to_matrix(rot2, tilt2, psi2)
        rel = E1.T.dot(np.asarray(L)).dot(E2).dot(np.asarray(R))
        d = float(rotation_angle_deg(rel))
        if d < best:
            best = d
    return best


# --------------------------------------------------------------------------- #
# vectorised versions (used by compare_runs on thousands of particles)
# --------------------------------------------------------------------------- #
def angular_distance_axes_array(poses1, poses2, ops):
    """Vectorised RELION axes metric.  ``poses`` are (N,3) arrays [rot,tilt,psi]."""
    E1 = euler_to_matrix(poses1[:, 0], poses1[:, 1], poses1[:, 2])
    N = E1.shape[0]
    best = np.full(N, 3600.0)
    for (L, R) in ops:
        E2 = _apply_op_to_pose_array(poses2, L, R)
        # per-row dot products
        dots = np.einsum("nij,nij->ni", E1, E2)          # (N,3)
        d = np.degrees(np.arccos(np.clip(dots, -1.0, 1.0))).mean(axis=1)
        d = np.where(d < ANG_EPS_DEG, 0.0, d)
        best = np.minimum(best, d)
    return best


def angular_distance_geodesic_array(poses1, poses2, ops):
    """Vectorised geodesic metric.  ``poses`` are (N,3) arrays [rot,tilt,psi]."""
    E1 = euler_to_matrix(poses1[:, 0], poses1[:, 1], poses1[:, 2])
    E1T = np.transpose(E1, (0, 2, 1))
    N = E1.shape[0]
    best = np.full(N, 3600.0)
    for (L, R) in ops:
        E2p = _apply_op_to_pose_array(poses2, L, R)      # (N,3,3) == L E2 R
        rel = np.matmul(E1T, E2p)                        # E1^T (L E2 R)
        tr = np.trace(rel, axis1=1, axis2=2)
        d = np.degrees(np.arccos(np.clip((tr - 1.0) / 2.0, -1.0, 1.0)))
        d = np.where(d < ANG_EPS_DEG, 0.0, d)
        best = np.minimum(best, d)
    return best


def _apply_op_to_pose_array(poses, L, R):
    """E' = L E R for a whole array of poses; returns (N,3,3) matrices."""
    N = len(poses)
    E = euler_to_matrix(poses[:, 0], poses[:, 1], poses[:, 2])
    Lb = np.broadcast_to(L, (N, 3, 3))
    eb = np.einsum("nij,jk->nik", E, R)       # E R
    out = np.einsum("nij,njk->nik", Lb, eb)   # L (E R)
    return out


# --------------------------------------------------------------------------- #
# self-test
# --------------------------------------------------------------------------- #
if __name__ == "__main__":
    rng = np.random.default_rng(0)
    ang = rng.uniform(-180, 180, size=(2000, 3))
    ang[:, 1] = rng.uniform(0, 180, size=2000)   # tilt in [0,180]
    M = euler_to_matrix(ang[:, 0], ang[:, 1], ang[:, 2])
    back = np.stack(matrix_to_euler(M), axis=1)
    M2 = euler_to_matrix(back[:, 0], back[:, 1], back[:, 2])
    err = np.max(np.abs(M - M2))
    print("euler round-trip max matrix error:", err)
    for g in ("C1", "C5", "D2", "D7"):
        ops = symmetry_operators(g)
        print("%s -> %d operators" % (g, len(ops)))

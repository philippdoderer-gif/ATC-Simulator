#include "AirportMesh.h"

#include <algorithm>
#include <cmath>
#include <cstdlib>
#include <numeric>

namespace atc {

static const double kTau = 6.283185307179586;
static const double kPi = 3.141592653589793;

double V3::length() const { return std::sqrt(x * x + y * y + z * z); }
V3 V3::normalized() const { double l = length(); return l > 1e-12 ? V3(x / l, y / l, z / l) : V3(0, 0, 1); }

static V3 MV(double x, double y, double z) { return V3(x, y, z); }
static const V3 kUp(0, 0, 1);
static const V3 kDown(0, 0, -1);
static double Cross2(const V2& a, const V2& b) { return a.x * b.y - a.y * b.x; }
static V2 Perp(const V2& a) { return V2(-a.y, a.x); }   // left perpendicular
static double Clampd(double v, double a, double b) { return v < a ? a : (v > b ? b : v); }
static double Lerpd(double a, double b, double t) { return a + (b - a) * t; }

size_t AirportScene::TotalTris() const {
	size_t n = 0;
	for (const MeshBuf& m : mesh) n += m.Tris();
	return n;
}

// ------------------------------------------------------------------ mesh buffer
uint32_t MeshBuf::Vert(const V3& p, const V3& n) {
	const uint32_t i = (uint32_t)Verts();
	P.push_back((float)p.x); P.push_back((float)p.y); P.push_back((float)p.z);
	N.push_back((float)n.x); N.push_back((float)n.y); N.push_back((float)n.z);
	C.push_back(color.r); C.push_back(color.g); C.push_back(color.b); C.push_back(color.a);
	U2.push_back(u2x); U2.push_back(u2y);
	const double hn = std::sqrt(n.x * n.x + n.y * n.y);
	if (hn < 0.05) { U0.push_back((float)p.x); U0.push_back((float)p.y); }
	else {
		const double dx = n.x / hn, dy = n.y / hn;
		const double along = -dy * p.x + dx * p.y;
		const double up = std::fabs(n.z) < 0.3 ? p.z : (dx * p.x + dy * p.y) / std::max(std::fabs(n.z), 0.2);
		U0.push_back((float)along); U0.push_back((float)up);
	}
	return i;
}

void MeshBuf::Tri(const V3& a, const V3& b, const V3& c, const V3& n) {
	const V3 f = (b - a).cross(c - a);
	if (f.length() < 1e-9) return;
	V3 nn = n.normalized();
	const uint32_t ia = Vert(a, nn);
	if (f.dot(nn) >= 0.0) { const uint32_t ib = Vert(b, nn), ic = Vert(c, nn); I.push_back(ia); I.push_back(ib); I.push_back(ic); }
	else { const uint32_t ic = Vert(c, nn), ib = Vert(b, nn); I.push_back(ia); I.push_back(ic); I.push_back(ib); }
}

void MeshBuf::Tri3(const V3& a, const V3& b, const V3& c, const V3& na, const V3& nb, const V3& nc) {
	const V3 f = (b - a).cross(c - a);
	if (f.length() < 1e-9) return;
	const V3 m = na + nb + nc;
	const uint32_t ia = Vert(a, na.normalized()), ib = Vert(b, nb.normalized()), ic = Vert(c, nc.normalized());
	I.push_back(ia);
	if (f.dot(m) >= 0.0) { I.push_back(ib); I.push_back(ic); }
	else { I.push_back(ic); I.push_back(ib); }
}

void MeshBuf::Quad(const V3& a, const V3& b, const V3& c, const V3& d, const V3& n) {
	Tri(a, b, c, n);
	Tri(a, c, d, n);
}

void MeshBuf::Box(const V2& c, double z, double along, double across, double height, const V2& ax) {
	const V2 a = ax.normalized();
	const V2 pr = Perp(a);
	const double hl = along * 0.5, hw = across * 0.5;
	V3 q[8];
	for (int i = 0; i < 8; ++i) {
		const double sa = (i & 1) ? hl : -hl, sb = (i & 2) ? hw : -hw, sz = (i & 4) ? height : 0.0;
		const V2 p = c + a * sa + pr * sb;
		q[i] = MV(p.x, p.y, z + sz);
	}
	const V3 A(a.x, a.y, 0), B(pr.x, pr.y, 0);
	Quad(q[1], q[3], q[7], q[5], A);
	Quad(q[0], q[4], q[6], q[2], -A);
	Quad(q[2], q[6], q[7], q[3], B);
	Quad(q[0], q[1], q[5], q[4], -B);
	Quad(q[4], q[5], q[7], q[6], kUp);
	Quad(q[0], q[2], q[3], q[1], kDown);
}

void MeshBuf::Cyl(const V3& a, const V3& b, double r, int segs, bool caps) {
	const V3 ax = (b - a).normalized();
	const V3 o1 = ax.cross(std::fabs(ax.z) < 0.9 ? kUp : V3(1, 0, 0)).normalized();
	const V3 o2 = ax.cross(o1);
	for (int k = 0; k < segs; ++k) {
		const double t0 = kTau * k / segs, t1 = kTau * (k + 1) / segs;
		const V3 d0 = o1 * std::cos(t0) + o2 * std::sin(t0);
		const V3 d1 = o1 * std::cos(t1) + o2 * std::sin(t1);
		Tri3(a + d0 * r, b + d0 * r, b + d1 * r, d0, d0, d1);
		Tri3(a + d0 * r, b + d1 * r, a + d1 * r, d0, d1, d1);
		if (caps) {
			Tri(b, b + d0 * r, b + d1 * r, ax);
			Tri(a, a + d1 * r, a + d0 * r, -ax);
		}
	}
}

void MeshBuf::Strip(double x1, double y1, double x2, double y2, double w, double z) {
	const double dx = x2 - x1, dy = y2 - y1, l = std::sqrt(dx * dx + dy * dy);
	if (l < 0.01) return;
	const double ox = -dy / l * w * 0.5, oy = dx / l * w * 0.5;
	Quad(MV(x1 + ox, y1 + oy, z), MV(x2 + ox, y2 + oy, z), MV(x2 - ox, y2 - oy, z), MV(x1 - ox, y1 - oy, z), kUp);
}

void MeshBuf::Lathe(const V3& c, const std::vector<V2>& prof, int segs, double hscale) {
	for (size_t i = 0; i + 1 < prof.size(); ++i) {
		const V2 p0 = prof[i], p1 = prof[i + 1];
		const double dh = (p1.x - p0.x) * hscale;
		const double slope = (p1.y - p0.y) / std::max(dh, 0.0001);
		for (int k = 0; k < segs; ++k) {
			const double t0 = kTau * k / segs, t1 = kTau * (k + 1) / segs;
			const V3 r0(std::cos(t0), std::sin(t0), 0), r1(std::cos(t1), std::sin(t1), 0);
			const V3 a = c + r0 * p0.y + V3(0, 0, p0.x * hscale), b = c + r1 * p0.y + V3(0, 0, p0.x * hscale);
			const V3 e = c + r0 * p1.y + V3(0, 0, p1.x * hscale), f = c + r1 * p1.y + V3(0, 0, p1.x * hscale);
			const V3 n0 = (r0 + V3(0, 0, -slope)).normalized(), n1 = (r1 + V3(0, 0, -slope)).normalized();
			Tri3(a, e, f, n0, n0, n1);
			Tri3(a, f, b, n0, n1, n1);
		}
	}
}

// ------------------------------------------------------------------ 2D geometry
double PolyArea(const std::vector<V2>& p) {
	double a = 0.0;
	for (size_t i = 0; i < p.size(); ++i) a += Cross2(p[i], p[(i + 1) % p.size()]);
	return a * 0.5;
}

bool PointInPoly(const std::vector<V2>& p, const V2& q) {
	bool in = false;
	for (size_t i = 0, j = p.size() - 1; i < p.size(); j = i++) {
		if (((p[i].y > q.y) != (p[j].y > q.y)) && (q.x < (p[j].x - p[i].x) * (q.y - p[i].y) / (p[j].y - p[i].y + 1e-300) + p[i].x)) in = !in;
	}
	return in;
}

static bool InTri(const V2& q, const V2& a, const V2& b, const V2& c) {
	const double d1 = Cross2(b - a, q - a), d2 = Cross2(c - b, q - b), d3 = Cross2(a - c, q - c);
	return d1 >= -1e-9 && d2 >= -1e-9 && d3 >= -1e-9;
}

std::vector<uint32_t> Triangulate(const std::vector<V2>& p) {
	std::vector<uint32_t> out;
	const size_t n = p.size();
	if (n < 3) return out;
	std::vector<uint32_t> idx(n);
	std::iota(idx.begin(), idx.end(), 0u);
	if (PolyArea(p) < 0.0) std::reverse(idx.begin(), idx.end());
	size_t start = 0;
	size_t guard = 0;
	while (idx.size() > 3 && guard++ < n * 4 + 16) {
		const size_t m = idx.size();
		bool clipped = false;
		for (size_t s = 0; s < m; ++s) {
			const size_t i = (start + s) % m;
			const uint32_t i0 = idx[(i + m - 1) % m], i1 = idx[i], i2 = idx[(i + 1) % m];
			const V2 &a = p[i0], &b = p[i1], &c = p[i2];
			if (Cross2(b - a, c - a) <= 1e-10) continue;
			bool ok = true;
			for (uint32_t j : idx) {
				if (j == i0 || j == i1 || j == i2) continue;
				const V2& q = p[j];
				if (q == a || q == b || q == c) continue;
				if (InTri(q, a, b, c)) { ok = false; break; }
			}
			if (!ok) continue;
			out.push_back(i0); out.push_back(i1); out.push_back(i2);
			idx.erase(idx.begin() + (long)i);
			start = i;
			clipped = true;
			break;
		}
		if (!clipped) {
			// no clean ear (degenerate input): drop the flattest vertex to make progress
			size_t best = 0;
			double bc = 1e300;
			for (size_t i = 0; i < m; ++i) {
				const V2 &a = p[idx[(i + m - 1) % m]], &b = p[idx[i]], &c = p[idx[(i + 1) % m]];
				const double cr = std::fabs(Cross2(b - a, c - a));
				if (cr < bc) { bc = cr; best = i; }
			}
			const uint32_t i0 = idx[(best + m - 1) % m], i1 = idx[best], i2 = idx[(best + 1) % m];
			if (Cross2(p[i1] - p[i0], p[i2] - p[i0]) > 1e-10) { out.push_back(i0); out.push_back(i1); out.push_back(i2); }
			idx.erase(idx.begin() + (long)best);
		}
	}
	if (idx.size() == 3 && Cross2(p[idx[1]] - p[idx[0]], p[idx[2]] - p[idx[0]]) > 1e-10) {
		out.push_back(idx[0]); out.push_back(idx[1]); out.push_back(idx[2]);
	}
	return out;
}

std::vector<V2> Keyhole(const std::vector<V2>& outer, std::vector<V2> h) {
	if (h.size() < 3) return outer;
	if (PolyArea(h) > 0.0) std::reverse(h.begin(), h.end());
	size_t hi = 0;
	for (size_t i = 0; i < h.size(); ++i) if (h[i].x > h[hi].x) hi = i;
	size_t ri = 0;
	double best = 1e300;
	for (size_t i = 0; i < outer.size(); ++i) {
		const double d = (outer[i] - h[hi]).dot(outer[i] - h[hi]);
		if (d < best) { best = d; ri = i; }
	}
	std::vector<V2> out;
	for (size_t i = 0; i <= ri; ++i) out.push_back(outer[i]);
	for (size_t k = 0; k <= h.size(); ++k) out.push_back(h[(hi + k) % h.size()]);
	for (size_t i = ri; i < outer.size(); ++i) out.push_back(outer[i]);
	return out;
}

std::vector<V2> ConvexHull(std::vector<V2> p) {
	std::sort(p.begin(), p.end(), [](const V2& a, const V2& b) { return a.x < b.x || (a.x == b.x && a.y < b.y); });
	if (p.size() < 3) return p;
	std::vector<V2> h(p.size() * 2);
	size_t k = 0;
	for (size_t i = 0; i < p.size(); ++i) {
		while (k >= 2 && Cross2(h[k - 1] - h[k - 2], p[i] - h[k - 2]) <= 0) --k;
		h[k++] = p[i];
	}
	for (size_t i = p.size() - 1, t = k + 1; i > 0; --i) {
		while (k >= t && Cross2(h[k - 1] - h[k - 2], p[i - 1] - h[k - 2]) <= 0) --k;
		h[k++] = p[i - 1];
	}
	h.resize(k - 1);
	return h;
}

std::vector<V2> OffsetPoly(const std::vector<V2>& in, double d) {
	std::vector<V2> p;
	for (const V2& q : in) if (p.empty() || q.dist(p.back()) > 0.05) p.push_back(q);
	if (p.size() > 2 && p.front().dist(p.back()) < 0.05) p.pop_back();
	const size_t n = p.size();
	if (n < 3) return {};
	std::vector<V2> out(n);
	for (size_t i = 0; i < n; ++i) {
		const V2 e0 = (p[i] - p[(i + n - 1) % n]).normalized(), e1 = (p[(i + 1) % n] - p[i]).normalized();
		const V2 n0(e0.y, -e0.x), n1(e1.y, -e1.x);   // outward (right side of a CCW ring)
		const double k = 1.0 + n0.dot(n1);
		if (k < 0.15) out[i] = p[i] + (n0 + n1).normalized() * d * 2.5;
		else out[i] = p[i] + (n0 + n1) * (d / k);
	}
	const double a0 = PolyArea(p), a1 = PolyArea(out);
	if (a1 <= 0.0) return {};
	if (d < 0.0 && a1 >= a0) return {};
	if (d > 0.0 && a1 <= a0) return {};
	return out;
}

struct Obb { V2 c, ax; double L = 0, W = 0, fill = 0; bool ok = false; };

static Obb MinBox(const std::vector<V2>& p) {
	Obb best;
	const std::vector<V2> hull = ConvexHull(p);
	if (hull.size() < 3) return best;
	double ba = 1e300;
	for (size_t i = 0; i < hull.size(); ++i) {
		const V2 e = hull[(i + 1) % hull.size()] - hull[i];
		if (e.length() < 0.01) continue;
		const V2 ax = e.normalized(), pr = Perp(ax);
		double mnx = 1e300, mny = 1e300, mxx = -1e300, mxy = -1e300;
		for (const V2& q : hull) {
			const double tx = q.dot(ax), ty = q.dot(pr);
			mnx = std::min(mnx, tx); mxx = std::max(mxx, tx); mny = std::min(mny, ty); mxy = std::max(mxy, ty);
		}
		const double a = (mxx - mnx) * (mxy - mny);
		if (a < ba) {
			ba = a;
			const double cx = (mnx + mxx) * 0.5, cy = (mny + mxy) * 0.5;
			best.c = ax * cx + pr * cy; best.ax = ax; best.L = mxx - mnx; best.W = mxy - mny; best.ok = true;
		}
	}
	if (!best.ok) return best;
	if (best.W > best.L) { std::swap(best.L, best.W); best.ax = Perp(best.ax); }
	best.fill = std::fabs(PolyArea(p)) / std::max(ba, 0.01);
	return best;
}

static bool SegSeg(const V2& a, const V2& b, const V2& c, const V2& d, V2& out) {
	const V2 r = b - a, s = d - c;
	const double den = Cross2(r, s);
	if (std::fabs(den) < 1e-12) return false;
	const double t = Cross2(c - a, s) / den, u = Cross2(c - a, r) / den;
	if (t < 0 || t > 1 || u < 0 || u > 1) return false;
	out = a + r * t;
	return true;
}

// parts of segment a-b inside the polygon and outside all holes
static std::vector<std::pair<V2, V2>> ClipSegment(const V2& a, const V2& b, const std::vector<V2>& poly, const std::vector<std::vector<V2>>& holes) {
	std::vector<double> ts = {0.0, 1.0};
	auto cut = [&](const std::vector<V2>& pp) {
		for (size_t i = 0; i < pp.size(); ++i) {
			V2 x;
			if (SegSeg(a, b, pp[i], pp[(i + 1) % pp.size()], x)) ts.push_back((x - a).length() / std::max((b - a).length(), 1e-9));
		}
	};
	cut(poly);
	for (const auto& h : holes) cut(h);
	std::sort(ts.begin(), ts.end());
	std::vector<std::pair<V2, V2>> out;
	for (size_t i = 0; i + 1 < ts.size(); ++i) {
		if (ts[i + 1] - ts[i] < 1e-6) continue;
		const V2 m = a.lerp(b, (ts[i] + ts[i + 1]) * 0.5);
		bool in = PointInPoly(poly, m);
		for (const auto& h : holes) if (in && PointInPoly(h, m)) in = false;
		if (in) out.push_back({a.lerp(b, ts[i]), a.lerp(b, ts[i + 1])});
	}
	return out;
}


// ------------------------------------------------------------------ random numbers (deterministic)
struct Rng {
	uint64_t s;
	explicit Rng(uint64_t seed) : s(seed * 2654435761ull + 1442695040888963407ull) {}
	double f() { s ^= s << 13; s ^= s >> 7; s ^= s << 17; return (double)(s >> 11) / 9007199254740992.0; }
	double range(double a, double b) { return a + (b - a) * f(); }
};

// ------------------------------------------------------------------ colours
static RGBA Col(double r, double g, double b, double a = 1.0) { RGBA c; c.r = (float)r; c.g = (float)g; c.b = (float)b; c.a = (float)a; return c; }
static RGBA Hex(const std::string& h) {
	if (h.size() < 7 || h[0] != '#') return Col(0.8, 0.8, 0.8);
	auto byte = [&](int i) { return (double)std::strtol(h.substr((size_t)i, 2).c_str(), nullptr, 16) / 255.0; };
	return Col(byte(1), byte(3), byte(5));
}
static RGBA Darken(const RGBA& c, double k) { return Col(c.r * (1 - k), c.g * (1 - k), c.b * (1 - k), c.a); }
static RGBA WithA(const RGBA& c, double a) { RGBA o = c; o.a = (float)a; return o; }

static const std::vector<std::string>& Pal(const std::string& key) {
	static const std::vector<std::string> office = {"#d9d4c8", "#c4c7c9", "#e6e2d8", "#a9a39a", "#8e9499", "#b9b2a4"};
	static const std::vector<std::string> residential = {"#ece6d8", "#e2d6c0", "#d8d2c8", "#f0ece2", "#e9dfcf"};
	static const std::vector<std::string> house = {"#f2ede2", "#e8dcc6", "#f4efe6", "#efe4d0"};
	static const std::vector<std::string> brick = {"#8a5a44", "#9a6a50", "#7a4c3a", "#a37458"};
	static const std::vector<std::string> industrial = {"#c6cbcf", "#aeb6bd", "#d8dadb", "#8f9ba6", "#b8c0b0", "#9fa8b2"};
	static const std::vector<std::string> hangar = {"#dfe3e6", "#c9d0d6", "#e8eaeb"};
	static const std::vector<std::string> flat = {"#7e8081", "#8d8f8f", "#6f7275", "#93918b"};
	static const std::vector<std::string> tiles = {"#9b4a33", "#a5553a", "#7d3e2c", "#8a4430", "#4a4b4e"};
	static const std::vector<std::string> tiles_uk = {"#5a5550", "#4a4d52", "#6b4a3a", "#56514c"};
	if (key == "office") return office;
	if (key == "residential") return residential;
	if (key == "house") return house;
	if (key == "brick") return brick;
	if (key == "industrial") return industrial;
	if (key == "hangar") return hangar;
	if (key == "tiles") return tiles;
	if (key == "tiles_uk") return tiles_uk;
	return flat;
}
static RGBA Pick(const std::string& key, double seed) {
	const auto& a = Pal(key);
	return Hex(a[(size_t)(seed * 997.0) % a.size()]);
}

// ------------------------------------------------------------------ builder
namespace {

std::vector<V2> Pts(const JVal& flat) {
	std::vector<V2> p;
	for (size_t i = 0; i + 1 < flat.size(); i += 2) p.push_back(V2(flat[i].num(), flat[i + 1].num()));
	if (p.size() > 3 && p.front().dist(p.back()) < 0.01) p.pop_back();
	if (PolyArea(p) < 0.0) std::reverse(p.begin(), p.end());
	return p;
}

struct Builder {
	const AirportInfo& ap;
	const JVal& D;
	AirportScene& S;
	MeshBuf& walls;
	MeshBuf& roofs;
	MeshBuf& detail;
	MeshBuf& glass;
	std::vector<std::vector<V2>> terminals;
	V2 towerXY;
	bool uk = false;
	struct Rw { std::string name; double x, y, ux, uy, len, w; };
	std::vector<Rw> rws;

	Builder(const AirportInfo& a, const JVal& d, AirportScene& s)
		: ap(a), D(d), S(s), walls(s.mesh[MK_Walls]), roofs(s.mesh[MK_Roofs]), detail(s.mesh[MK_Detail]), glass(s.mesh[MK_Glass]) {}

	// walls of one ring (CCW = outer, CW = courtyard) from z0 to z1
	void Ring(const std::vector<V2>& p, double z0, double z1, MeshBuf& k) {
		for (size_t i = 0; i < p.size(); ++i) {
			const V2 a = p[i], b = p[(i + 1) % p.size()];
			const V2 d = b - a;
			const double l = d.length();
			if (l < 0.05) continue;
			const V3 out = V3(d.y, -d.x, 0).normalized();
			k.Quad(MV(a.x, a.y, z0), MV(b.x, b.y, z0), MV(b.x, b.y, z1), MV(a.x, a.y, z1), out);
		}
	}

	void Fill(const std::vector<V2>& p, const std::vector<std::vector<V2>>& holes, double z, MeshBuf& k, bool down = false) {
		std::vector<V2> poly = p;
		for (const auto& h : holes) poly = Keyhole(poly, h);
		std::vector<uint32_t> idx = Triangulate(poly);
		if (idx.empty()) { poly = p; idx = Triangulate(poly); }
		const V3 n = down ? kDown : kUp;
		for (size_t i = 0; i + 2 < idx.size(); i += 3) {
			const V2 a = poly[idx[i]], b = poly[idx[i + 1]], c = poly[idx[i + 2]];
			k.Tri(MV(a.x, a.y, z), MV(b.x, b.y, z), MV(c.x, c.y, z), n);
		}
	}

	std::vector<V2> Inner(const std::vector<V2>& p, double d) { return OffsetPoly(p, -d); }
	std::vector<V2> Outer(const std::vector<V2>& p, double d) { std::vector<V2> o = OffsetPoly(p, d); return o.empty() ? p : o; }

	void Cap(const std::vector<V2>& outer, const std::vector<V2>& inner, double z, MeshBuf& k) {
		const std::vector<V2> poly = Keyhole(outer, inner);
		const std::vector<uint32_t> idx = Triangulate(poly);
		for (size_t i = 0; i + 2 < idx.size(); i += 3) {
			const V2 a = poly[idx[i]], b = poly[idx[i + 1]], c = poly[idx[i + 2]];
			k.Tri(MV(a.x, a.y, z), MV(b.x, b.y, z), MV(c.x, c.y, z), kUp);
		}
	}

	// -------------------------------------------------------------- one building
	void Building(const JVal& b) {
		std::vector<V2> p = Pts(b["p"]);
		if (p.size() < 3) return;
		std::vector<std::vector<V2>> holes;
		for (size_t i = 0; i < b["h"].size(); ++i) {
			std::vector<V2> hp = Pts(b["h"][i]);
			std::reverse(hp.begin(), hp.end());
			if (hp.size() >= 3) holes.push_back(hp);
		}
		const std::string cls = b["c"].str();
		const double z0 = b["z0"].num(), z1 = std::max(b["z1"].num(3.0), z0 + 1.0);
		const double area = std::fabs(PolyArea(p));
		// our own control tower replaces the OSM one
		if (PointInPoly(p, towerXY) || (cls == "tower" && p[0].dist(towerXY) < 120.0)) return;
		const double seed = std::fmod(std::fabs(p[0].x * 0.137 + p[0].y * 0.071), 1.0);
		const double lv = b["lv"].num(0.0);
		const std::string roof = b["r"].str();
		const double rh = b["rh"].num(0.0);
		if (cls == "parking") { Parking(p, holes, z0, z1, lv, b, seed); return; }
		if (cls == "canopy") { Canopy(p, holes, z1, area, b); return; }
		if (cls == "tank") { Tank(p, z0, z1, rh, b, seed); return; }
		int style = 0;
		double lh = 3.0;
		RGBA wc;
		int flatKind = 0, pitchedKind = 1;
		RGBA rc = Pick("flat", seed);
		if (cls == "terminal") {
			style = 2; lh = lv <= 0.0 ? 5.0 : Clampd((z1 - z0) / lv, 3.5, 7.0);
			wc = Col(0.80, 0.82, 0.84); flatKind = 2; rc = Col(0.72, 0.74, 0.76);
		} else if (cls == "office") {
			style = 1; lh = lv <= 0.0 ? 3.6 : Clampd((z1 - z0) / lv, 3.0, 4.5);
			wc = Pick("office", seed);
		} else if (cls == "residential") {
			style = uk ? 6 : 0; lh = 3.0; wc = Pick(uk ? "brick" : "residential", seed);
		} else if (cls == "house") {
			style = uk ? 6 : 0; lh = 2.8; wc = Pick(uk ? "brick" : "house", seed);
			rc = Pick(uk ? "tiles_uk" : "tiles", seed); pitchedKind = (uk && seed > 0.5) ? 3 : 1;
		} else if (cls == "shed") {
			style = area < 60.0 ? 0 : 3; lh = 3.0;
			wc = style == 0 ? Pick("house", seed) : Pick("industrial", seed);
			rc = area < 60.0 ? Pick(uk ? "tiles_uk" : "tiles", seed) : Pick("flat", seed); pitchedKind = area < 60.0 ? 1 : 2;
		} else if (cls == "industrial") {
			style = 3; wc = Pick("industrial", seed); pitchedKind = 2;
		} else if (cls == "hangar") {
			style = 3; wc = Pick("hangar", seed); pitchedKind = 2; rc = Col(0.62, 0.65, 0.68);
		} else if (cls == "tower") {
			style = 4; wc = Col(0.82, 0.82, 0.80);
		} else {
			if (area > 500.0 || z1 - z0 > 10.0) {
				style = z1 - z0 < 14.0 ? 3 : 1;
				wc = Pick(style == 3 ? "industrial" : "office", seed);
				pitchedKind = 2;
			} else {
				style = uk ? 6 : 0;
				wc = Pick(uk ? "brick" : "house", seed);
				rc = Pick(uk ? "tiles_uk" : "tiles", seed);
			}
		}
		if (b.has("wc")) wc = Hex(b["wc"].str());
		if (b.has("rc")) rc = Hex(b["rc"].str());
		walls.color = WithA(wc, seed);
		walls.u2x = (float)style; walls.u2y = (float)lh;
		static const char* kPitched[] = {"gabled", "hipped", "pyramidal", "round", "skillion", "gambrel", "half-hipped", "mansard", "half_hipped"};
		bool pitched = false;
		for (const char* r : kPitched) if (roof == r) pitched = true;
		Obb ob;
		if (pitched) ob = MinBox(p);
		if (pitched && (!ob.ok || ob.fill < 0.8 || rh <= 0.1)) pitched = false;
		const double zw = pitched ? z1 - rh : z1;
		Ring(p, z0, zw, walls);
		for (const auto& h : holes) Ring(h, z0, zw, walls);
		if (cls == "hangar") HangarDoor(p, z0, zw, wc);
		if (z0 > 0.5) { detail.color = Darken(wc, 0.3); Fill(p, holes, z0, detail, true); }
		if (pitched) {
			roofs.color = WithA(rc, seed);
			roofs.u2x = (float)pitchedKind; roofs.u2y = 0;
			Pitched(ob, roof, zw, z1, cls == "house" || cls == "shed" || cls == "residential", b["ro"].str());
			return;
		}
		roofs.color = WithA(rc, seed);
		roofs.u2x = (float)flatKind; roofs.u2y = 0;
		double para = 0.0;
		if (area > 120.0 && cls != "shed" && cls != "house") para = cls != "terminal" ? 0.9 : 1.4;
		if (cls == "terminal") {
			TerminalRoof(p, holes, z1, area);
		} else if (para > 0.0) {
			std::vector<V2> inner = Inner(p, 0.35);
			detail.color = style != 2 ? Darken(wc, 0.08) : Col(0.74, 0.76, 0.78);
			Ring(p, zw, zw + para, detail);
			if (inner.size() >= 3) {
				std::vector<V2> rev = inner;
				std::reverse(rev.begin(), rev.end());
				Ring(rev, zw, zw + para, detail);
				Cap(p, inner, zw + para, detail);
				Fill(inner, holes, zw, roofs);
			} else {
				Fill(p, holes, zw, roofs);
			}
			if (area > 700.0 && (cls == "office" || cls == "industrial" || cls == "generic" || cls == "hangar" || cls == "residential"))
				Plant(inner.size() >= 3 ? inner : p, zw, area, seed);
		} else {
			Fill(p, holes, zw, roofs);
		}
	}

	void Plant(const std::vector<V2>& p, double z, double area, double seed) {
		Rng r((uint64_t)(seed * 100000.0) + 3);
		const Obb ob = MinBox(p);
		if (!ob.ok) return;
		const int n = (int)Clampd(area / 1400.0, 1, 14);
		for (int i = 0; i < n; ++i) {
			const V2 q = ob.c + ob.ax * (r.range(-0.42, 0.42) * ob.L) + Perp(ob.ax) * (r.range(-0.38, 0.38) * ob.W);
			if (!PointInPoly(p, q)) continue;
			const double sx = r.range(2.5, 8.0), sy = r.range(1.8, 4.0), sz = r.range(1.2, 2.6);
			const double k = r.range(0.85, 1.05);
			detail.color = Col(0.78 * k, 0.79 * k, 0.80 * k);
			detail.Box(q, z, sx, sy, sz, ob.ax);
			if (r.f() < 0.5) {
				detail.color = Col(0.35, 0.36, 0.37);
				detail.Cyl(MV(q.x, q.y, z + sz), MV(q.x, q.y, z + sz + 0.35), std::min(sx, sy) * 0.32, 10);
			}
		}
	}

	void TerminalRoof(const std::vector<V2>& p, const std::vector<std::vector<V2>>& holes, double z, double area) {
		const std::vector<V2> ov = Outer(p, 3.0);
		detail.color = Col(0.86, 0.87, 0.88);
		Ring(ov, z, z + 1.3, detail);   // fascia
		Fill(ov, {}, z, detail, true);  // soffit
		roofs.color = Col(0.70, 0.72, 0.74, 0.3);
		roofs.u2x = 2;
		Fill(ov, holes, z + 1.3, roofs);
		const Obb ob = MinBox(p);
		if (!ob.ok || area < 3000.0) return;
		const V2 pr = Perp(ob.ax);
		const int rows = (int)Clampd(ob.W / 40.0, 1, 4);
		glass.color = Col(0.55, 0.70, 0.80, 0.55);
		for (int k = 0; k < rows; ++k) {
			const double off = (k + 0.5) / rows - 0.5;
			for (double t = -0.45; t < 0.45; t += 0.06) {
				const V2 q = ob.c + ob.ax * (t * ob.L) + pr * (off * ob.W);
				if (PointInPoly(p, q)) glass.Box(q, z + 1.3, std::min(18.0, ob.L * 0.04), 4.0, 1.1, ob.ax);
			}
		}
	}

	void HangarDoor(const std::vector<V2>& p, double z0, double zw, const RGBA& wc) {
		int best = -1;
		double score = -1e300;
		V2 c;
		for (const V2& q : p) c = c + q;
		c = c * (1.0 / (double)p.size());
		const V2 toField = (S.center - c).normalized();
		for (size_t i = 0; i < p.size(); ++i) {
			const V2 d = p[(i + 1) % p.size()] - p[i];
			if (d.length() < 20.0) continue;
			const V2 out = V2(d.y, -d.x).normalized();
			const double s = out.dot(toField) * 0.5 + d.length() / 200.0;
			if (s > score) { score = s; best = (int)i; }
		}
		if (best < 0) return;
		const V2 a = p[(size_t)best], b = p[((size_t)best + 1) % p.size()];
		const V2 d = b - a, dn = d.normalized();
		const V2 out = V2(d.y, -d.x).normalized();
		const double dh = (zw - z0) * 0.82;
		const V2 a2 = a + dn * 3.0 + out * 0.15, b2 = b - dn * 3.0 + out * 0.15;
		walls.color = Col(wc.r * 0.92, wc.g * 0.92, wc.b * 0.95, 0.5);
		walls.u2x = 5; walls.u2y = (float)dh;
		walls.Quad(MV(a2.x, a2.y, z0), MV(b2.x, b2.y, z0), MV(b2.x, b2.y, z0 + dh), MV(a2.x, a2.y, z0 + dh), V3(out.x, out.y, 0));
		detail.color = Col(0.32, 0.34, 0.36);
		const V2 mid = (a2 + b2) * 0.5 + out * 0.4;
		detail.Box(mid, z0 + dh, a2.dist(b2) + 2.0, 1.2, 0.8, dn);
	}

	static V3 FaceUp(const V3& a, const V3& b, const V3& c) {
		V3 n = (b - a).cross(c - a).normalized();
		return n.z >= 0.0 ? n : -n;
	}

	void Pitched(const Obb& ob, const std::string& roof, double zw, double z1, bool overhang, const std::string& ro) {
		V2 ax = ob.ax;
		double L = ob.L, W = ob.W;
		if (ro == "across") { ax = Perp(ax); std::swap(L, W); }
		const V2 pr = Perp(ax);
		const V2 c = ob.c;
		const double rh = z1 - zw;
		const double o = overhang ? 0.45 : 0.0;
		const double slope = rh / std::max(W * 0.5, 0.1);
		const double ze = zw - o * slope;
		const double hl = L * 0.5 + o, hw = W * 0.5 + o;
		auto M = [&](double a, double bb, double z) { const V2 q = c + ax * a + pr * bb; return MV(q.x, q.y, z); };
		const V3 axn(ax.x, ax.y, 0), prn(pr.x, pr.y, 0);
		if (roof == "hipped" || roof == "half-hipped" || roof == "half_hipped" || roof == "mansard") {
			const double r = std::max(L * 0.5 - W * 0.5, 0.0);
			roofs.Quad(M(-hl, -hw, ze), M(hl, -hw, ze), M(r, 0, z1), M(-r, 0, z1), FaceUp(M(-hl, -hw, ze), M(hl, -hw, ze), M(r, 0, z1)));
			roofs.Quad(M(hl, hw, ze), M(-hl, hw, ze), M(-r, 0, z1), M(r, 0, z1), FaceUp(M(hl, hw, ze), M(-hl, hw, ze), M(-r, 0, z1)));
			roofs.Tri(M(-hl, hw, ze), M(-hl, -hw, ze), M(-r, 0, z1), FaceUp(M(-hl, hw, ze), M(-hl, -hw, ze), M(-r, 0, z1)));
			roofs.Tri(M(hl, -hw, ze), M(hl, hw, ze), M(r, 0, z1), FaceUp(M(hl, -hw, ze), M(hl, hw, ze), M(r, 0, z1)));
		} else if (roof == "pyramidal") {
			const V3 apex = M(0, 0, z1);
			const V3 q[4] = {M(-hl, -hw, ze), M(hl, -hw, ze), M(hl, hw, ze), M(-hl, hw, ze)};
			for (int i = 0; i < 4; ++i) roofs.Tri(q[i], q[(i + 1) % 4], apex, FaceUp(q[i], q[(i + 1) % 4], apex));
		} else if (roof == "round") {
			const int n = 10;
			double pb = 0, pz = 0;
			V3 p0, p1;
			for (int i = 0; i <= n; ++i) {
				const double t = kPi * i / n;
				const double bb = -std::cos(t) * hw, z = zw + std::sin(t) * rh;
				const V3 c0 = M(-hl, bb, z), c1 = M(hl, bb, z);
				if (i > 0) {
					roofs.Quad(p0, p1, c1, c0, FaceUp(p0, p1, c1));
					for (double e : {-1.0, 1.0}) {
						const double ea = e * L * 0.5;
						const V3 en = axn * e;
						walls.Tri(M(ea, pb, zw), M(ea, pb, pz), M(ea, bb, z), en);
						walls.Tri(M(ea, pb, zw), M(ea, bb, z), M(ea, bb, zw), en);
					}
				}
				p0 = c0; p1 = c1; pb = bb; pz = z;
			}
		} else if (roof == "skillion") {
			roofs.Quad(M(-hl, -hw, ze), M(hl, -hw, ze), M(hl, hw, z1), M(-hl, hw, z1), FaceUp(M(-hl, -hw, ze), M(hl, -hw, ze), M(hl, hw, z1)));
			for (double e : {-1.0, 1.0}) {
				const double ea = e * L * 0.5;
				walls.Tri(M(ea, -W * 0.5, zw), M(ea, W * 0.5, zw), M(ea, W * 0.5, z1), axn * e);
			}
		} else {   // gabled (gambrel approximated)
			roofs.Quad(M(-hl, -hw, ze), M(hl, -hw, ze), M(hl, 0, z1), M(-hl, 0, z1), FaceUp(M(-hl, -hw, ze), M(hl, -hw, ze), M(hl, 0, z1)));
			roofs.Quad(M(hl, hw, ze), M(-hl, hw, ze), M(-hl, 0, z1), M(hl, 0, z1), FaceUp(M(hl, hw, ze), M(-hl, hw, ze), M(-hl, 0, z1)));
			for (double e : {-1.0, 1.0}) {
				const double ea = e * L * 0.5;
				walls.Tri(M(ea, -W * 0.5, zw), M(ea, W * 0.5, zw), M(ea, 0, z1), axn * e);
			}
			if (overhang) {
				roofs.Quad(M(-hl, -hw, ze - 0.12), M(hl, -hw, ze - 0.12), M(hl, -hw, ze), M(-hl, -hw, ze), -prn);
				roofs.Quad(M(-hl, hw, ze - 0.12), M(hl, hw, ze - 0.12), M(hl, hw, ze), M(-hl, hw, ze), prn);
			}
		}
	}

	// -------------------------------------------------------------- special building types
	void Parking(const std::vector<V2>& p, const std::vector<std::vector<V2>>& holes, double z0, double z1, double lv, const JVal& b, double seed) {
		int levels = lv > 0.0 ? (int)lv : std::max((int)std::round((z1 - z0) / 3.0), 1);
		levels = (int)Clampd(levels, 1, 14);
		const double dz = (z1 - z0) / levels;
		const RGBA conc = b.has("wc") ? Hex(b["wc"].str()) : Col(0.80, 0.79, 0.76);
		const std::vector<V2> core = Inner(p, 1.6);
		walls.color = Col(0.16, 0.16, 0.17, seed);
		walls.u2x = 4; walls.u2y = 3;
		if (core.size() >= 3) Ring(core, z0, z1, walls);
		for (int k = 1; k <= levels; ++k) {
			const double z = z0 + k * dz;
			walls.color = WithA(conc, seed);
			Ring(p, z - 0.45, z + 1.0, walls);
			detail.color = Darken(conc, 0.25);
			Fill(p, holes, z - 0.45, detail, true);
		}
		detail.color = Darken(conc, 0.1);
		const std::vector<V2> inner = Inner(p, 0.6);
		if (inner.size() >= 3) {
			double run = 0.0;
			for (size_t i = 0; i < inner.size(); ++i) {
				const V2 a = inner[i], c = inner[(i + 1) % inner.size()];
				const double l = a.dist(c);
				for (double t = std::fmod(8.0 - std::fmod(run, 8.0), 8.0); t < l; t += 8.0) detail.Box(a.lerp(c, t / l), z0, 0.5, 0.5, z1 - z0, V2(1, 0));
				run += l;
			}
		}
		roofs.color = Col(0.3, 0.3, 0.31, seed);
		roofs.u2x = 5;
		Fill(p, holes, z1, roofs);
		const Obb ob = MinBox(p);
		if (!ob.ok) return;
		const V2 pr = Perp(ob.ax);
		for (double e : {-0.46, 0.46}) {
			const V2 q = ob.c + ob.ax * (e * ob.L);
			if (!PointInPoly(p, q)) continue;
			walls.color = Col(conc.r * 0.95, conc.g * 0.95, conc.b * 0.95, seed);
			walls.u2x = 4; walls.u2y = 3;
			std::vector<V2> sq = {q + ob.ax * -3.0 + pr * -3.0, q + ob.ax * 3.0 + pr * -3.0, q + ob.ax * 3.0 + pr * 3.0, q + ob.ax * -3.0 + pr * 3.0};
			if (PolyArea(sq) < 0.0) std::reverse(sq.begin(), sq.end());
			Ring(sq, z1, z1 + 3.5, walls);
			roofs.u2x = 0; roofs.color = Col(0.5, 0.5, 0.5, seed);
			Fill(sq, {}, z1 + 3.5, roofs);
			roofs.u2x = 5; roofs.color = Col(0.3, 0.3, 0.31, seed);
		}
		// cars on the top deck, in rows
		Rng r((uint64_t)(seed * 99991.0) + 5);
		static const double cs[8][3] = {{0.9, 0.9, 0.9}, {0.1, 0.1, 0.11}, {0.55, 0.56, 0.58}, {0.3, 0.32, 0.36}, {0.62, 0.1, 0.08},
			{0.12, 0.2, 0.42}, {0.75, 0.75, 0.76}, {0.2, 0.22, 0.2}};
		const double yaw = std::atan2(pr.y, pr.x);
		const std::vector<V2>& area = core.size() >= 3 ? core : p;
		for (double row = -ob.W * 0.5 + 6.0; row < ob.W * 0.5 - 4.0; row += 8.0)
			for (double t = -ob.L * 0.5 + 3.0; t < ob.L * 0.5 - 3.0; t += 2.5) {
				const V2 q = ob.c + ob.ax * t + pr * row;
				if (r.f() < 0.55 && PointInPoly(area, q)) {
					const double* cc = cs[(size_t)(r.f() * 7.999)];
					S.cars.push_back({(float)q.x, (float)q.y, (float)z1, (float)(yaw + (r.f() < 0.5 ? kPi : 0.0)), (float)cc[0], (float)cc[1], (float)cc[2]});
				}
			}
	}

	void Canopy(const std::vector<V2>& p, const std::vector<std::vector<V2>>& holes, double z1, double area, const JVal& b) {
		const bool big = area > 15000.0;
		double top = z1, th = 0.7;
		if (big) { top = std::max(z1, 30.0); th = 1.2; }
		const RGBA col = b.has("rc") ? Hex(b["rc"].str()) : Col(0.86, 0.87, 0.88);
		detail.color = col;
		Ring(p, top - th, top, detail);
		Fill(p, holes, top - th, detail, true);
		const Obb ob = MinBox(p);
		if (big) {
			glass.color = Col(0.70, 0.82, 0.90, 0.35);
			Fill(p, holes, top, glass);
			if (ob.ok) {
				const V2 pr = Perp(ob.ax);
				detail.color = Col(0.9, 0.9, 0.92);
				for (int dir = 0; dir < 2; ++dir) {
					const V2 u = dir == 0 ? ob.ax : pr, v = dir == 0 ? pr : ob.ax;
					const double span = dir == 0 ? ob.L : ob.W, other = dir == 0 ? ob.W : ob.L;
					for (double t = -span * 0.5 + 6.0; t < span * 0.5; t += dir == 0 ? 12.0 : 18.0) {
						const V2 a0 = ob.c + u * t - v * other, a1 = ob.c + u * t + v * other;
						for (const auto& sg : ClipSegment(a0, a1, p, holes)) {
							const V2 dd = sg.second - sg.first;
							if (dd.length() < 0.5) continue;
							detail.Box((sg.first + sg.second) * 0.5, top, dd.length(), 0.45, 0.35, dd.normalized());
						}
					}
				}
			}
		} else {
			roofs.color = Col(col.r * 0.9, col.g * 0.9, col.b * 0.9, 0.5);
			roofs.u2x = 2;
			Fill(p, holes, top, roofs);
		}
		if (!ob.ok) return;
		const V2 pr = Perp(ob.ax);
		const double step = big ? 38.0 : 10.0;
		detail.color = Col(0.82, 0.83, 0.85);
		int n = 0;
		for (double a = -ob.L * 0.5 + step * 0.5; a < ob.L * 0.5 && n < 400; a += step)
			for (double bb = -ob.W * 0.5 + step * 0.5; bb < ob.W * 0.5 && n < 400; bb += step) {
				const V2 q = ob.c + ob.ax * a + pr * bb;
				if (PointInPoly(p, q)) { detail.Cyl(MV(q.x, q.y, 0), MV(q.x, q.y, top - th), big ? 1.4 : 0.25, big ? 14 : 6, false); ++n; }
			}
	}

	void Tank(const std::vector<V2>& p, double z0, double z1, double rh, const JVal& b, double seed) {
		V2 c;
		for (const V2& q : p) c = c + q;
		c = c * (1.0 / (double)p.size());
		const double r = std::sqrt(std::fabs(PolyArea(p)) / kPi);
		const double h = z1 - z0;
		if (rh <= 0.0) rh = r * 0.18;
		const RGBA col = b.has("wc") ? Hex(b["wc"].str()) : Col(0.88, 0.88, 0.86);
		const int segs = 24;
		walls.color = WithA(col, seed);
		walls.u2x = 4; walls.u2y = 3;
		std::vector<V2> circ;
		for (int i = 0; i < segs; ++i) { const double t = kTau * i / segs; circ.push_back(c + V2(std::cos(t), std::sin(t)) * r); }
		Ring(circ, z0, z0 + h - rh, walls);
		roofs.color = Col(col.r * 0.9, col.g * 0.9, col.b * 0.9, seed);
		roofs.u2x = 2;
		const V3 apex = MV(c.x, c.y, z0 + h);
		for (int i = 0; i < segs; ++i) {
			const V2 a = circ[(size_t)i], bb = circ[(size_t)(i + 1) % segs];
			const V3 A = MV(a.x, a.y, z0 + h - rh), B = MV(bb.x, bb.y, z0 + h - rh);
			roofs.Tri(A, B, apex, FaceUp(A, B, apex));
		}
		detail.color = Col(0.3, 0.3, 0.32);
		detail.Cyl(MV(c.x + r, c.y, z0), MV(c.x + r * 0.8, c.y + r * 0.6, z0 + h - rh), 0.15, 4);
	}

	// -------------------------------------------------------------- jet bridges
	void Tube(const V2& a, const V2& b, double za, double zb, double w, double h) {
		const V2 d = b - a;
		if (d.length() < 0.5) return;
		const V2 pr = Perp(d).normalized() * (w * 0.5);
		const V3 A[4] = {MV(a.x - pr.x, a.y - pr.y, za), MV(a.x + pr.x, a.y + pr.y, za), MV(a.x + pr.x, a.y + pr.y, za + h), MV(a.x - pr.x, a.y - pr.y, za + h)};
		const V3 B[4] = {MV(b.x - pr.x, b.y - pr.y, zb), MV(b.x + pr.x, b.y + pr.y, zb), MV(b.x + pr.x, b.y + pr.y, zb + h), MV(b.x - pr.x, b.y - pr.y, zb + h)};
		const V3 ctr = (A[0] + A[2] + B[0] + B[2]) * 0.25;
		for (int i = 0; i < 4; ++i) {
			const int j = (i + 1) % 4;
			const V3 mid = (A[i] + A[j] + B[i] + B[j]) * 0.25;
			detail.Quad(A[i], A[j], B[j], B[i], (mid - ctr).normalized());
		}
		detail.Quad(A[0], A[1], A[2], A[3], (A[0] - B[0]).normalized());
		detail.Quad(B[0], B[1], B[2], B[3], (B[0] - A[0]).normalized());
	}

	void Bridge(const V2& a, const V2& b, double za, double zb) {
		detail.color = Col(0.70, 0.72, 0.74);
		Tube(a, b, za, zb, 2.8, 2.9);
		detail.color = Col(0.64, 0.66, 0.68);
		Tube(a, a.lerp(b, 0.5), za, Lerpd(za, zb, 0.5), 3.0, 3.1);
		const V2 d = (b - a).normalized();
		detail.color = Col(0.58, 0.60, 0.62);
		detail.Box(b + d * 1.5, zb - 0.2, 3.2, 3.2, 4.0, d);
		detail.color = Col(0.15, 0.15, 0.16);
		detail.Box(b + d * 3.2, zb, 0.6, 2.6, 3.0, d);
		const V2 q = a.lerp(b, 0.7);
		const double zq = Lerpd(za, zb, 0.7);
		const V2 pr = Perp(d);
		detail.color = Col(0.4, 0.42, 0.44);
		for (double e : {-1.0, 1.0}) { const V2 c = q + pr * e; detail.Cyl(MV(c.x, c.y, 0.6), MV(c.x, c.y, zq), 0.22, 6, false); }
		detail.color = Col(0.12, 0.12, 0.12);
		detail.Box(q, 0.0, 1.4, 0.9, 3.0, d);
		detail.color = Col(0.72, 0.74, 0.76);
		detail.Cyl(MV(a.x, a.y, 0.0), MV(a.x, a.y, za - 0.4), 0.6, 10, false);
		detail.Cyl(MV(a.x, a.y, za - 0.4), MV(a.x, a.y, za + 3.0), 2.3, 14);
	}

	void JetBridges(const JVal& osm) {
		std::vector<std::vector<V2>> osmPts;
		for (size_t l = 0; l < osm.size(); ++l) {
			std::vector<V2> pts;
			for (size_t i = 0; i + 1 < osm[l].size(); i += 2) pts.push_back(V2(osm[l][i].num(), osm[l][i + 1].num()));
			if (pts.size() >= 2) { osmPts.push_back(pts); Bridge(pts.front(), pts.back(), 4.8, 3.9); }
		}
		const JVal& st = D["st"];
		for (size_t si = 0; si < st.size(); ++si) {
			const V2 p(st[si][0].num(), st[si][1].num());
			const double th = (90.0 - st[si][3].num()) * kPi / 180.0;
			const V2 dir(std::cos(th), std::sin(th)), left = Perp(dir);
			V2 hit;
			double hd = 1e300;
			for (const auto& t : terminals)
				for (size_t i = 0; i < t.size(); ++i) {
					V2 x;
					if (SegSeg(p + dir * 8.0, p + dir * 85.0, t[i], t[(i + 1) % t.size()], x)) {
						const double d = x.dist(p);
						if (d < hd) { hd = d; hit = x; }
					}
				}
			if (hd > 1e299 || hd < 18.0) continue;
			const V2 door = p + dir * 14.5 + left * 2.6;
			bool nearOsm = false;
			for (const auto& line : osmPts) for (const V2& q : line) if (q.dist(door) < 25.0) nearOsm = true;
			if (nearOsm) continue;
			const V2 rot = hit - dir * 5.0 + left * std::min(9.0, hd * 0.25);
			const V2 fl = hit + left * std::min(9.0, hd * 0.25);
			detail.color = Col(0.78, 0.80, 0.82);
			Tube(fl, rot, 5.2, 5.2, 2.8, 3.0);
			Bridge(rot, door + left * 1.2, 5.2, 4.0);
		}
	}

	// -------------------------------------------------------------- airfield
	void Surfaces() {
		MeshBuf& conc = S.mesh[MK_Concrete];
		MeshBuf& asph = S.mesh[MK_Asphalt];
		MeshBuf& rwm = S.mesh[MK_Runway];
		const JVal& aps = D["ap"];
		for (size_t i = 0; i < aps.size(); ++i) {
			const std::vector<V2> p = Pts(aps[i]);
			if (p.size() < 3) continue;
			const std::vector<uint32_t> idx = Triangulate(p);
			for (size_t k = 0; k + 2 < idx.size(); k += 3) {
				const V2 a = p[idx[k]], b = p[idx[k + 1]], c = p[idx[k + 2]];
				conc.Tri(MV(a.x, a.y, 0.0), MV(b.x, b.y, 0.0), MV(c.x, c.y, 0.0), kUp);
			}
		}
		const JVal& tp = D["tp"];
		for (size_t i = 0; i < tp.size(); ++i) asph.Strip(tp[i][0].num(), tp[i][1].num(), tp[i][2].num(), tp[i][3].num(), 23.0, 0.05);
		const JVal& sl = D["sl"];
		for (size_t s = 0; s < sl.size(); ++s)
			for (size_t i = 0; i + 3 < sl[s].size(); i += 2)
				asph.Strip(sl[s][i].num(), sl[s][i + 1].num(), sl[s][i + 2].num(), sl[s][i + 3].num(), 8.0, 0.03);
		const JVal& rw = D["rw"];
		for (size_t i = 0; i < rw.size(); ++i) {
			const JVal& r = rw[i];
			asph.Strip(r["a"][0].num(), r["a"][1].num(), r["b"][0].num(), r["b"][1].num(), r["w"].num() + 15.0, 0.02);
			rwm.Strip(r["a"][0].num(), r["a"][1].num(), r["b"][0].num(), r["b"][1].num(), r["w"].num(), 0.09);
		}
	}

	void Markings() {
		MeshBuf& white = S.mesh[MK_White];
		MeshBuf& yellow = S.mesh[MK_Yellow];
		for (const Rw& r : rws) {
			const double L = r.len, hw = r.w / 2.0;
			auto at = [&](double d, double o) { return V2(r.x + r.ux * d - r.uy * o, r.y + r.uy * d + r.ux * o); };
			auto paint = [&](double d0, double o0, double d1, double o1, double w) { const V2 a = at(d0, o0), b = at(d1, o1); white.Strip(a.x, a.y, b.x, b.y, w, 0.14); };
			if (!r.name.empty() && r.name[0] == '2') {
				for (double o : {-hw + 1.5, hw - 1.5}) paint(0.0, o, L, o, 0.9);
				for (double d = 180.0; d < L - 180.0; d += 50.0) paint(d, 0.0, d + 30.0, 0.0, 0.9);
			}
			for (double o2 = -hw + 3.0; o2 <= hw - 3.0; o2 += 3.6) if (std::fabs(o2) > 2.5) paint(6.0, o2, 51.0, o2, 1.8);
			for (double o : {-11.0, 11.0}) {
				paint(400.0, o, 460.0, o, 9.0);
				for (double dd : {150.0, 300.0, 600.0, 750.0, 900.0}) {
					const int pairs = dd < 200 ? 3 : (dd < 700 ? 2 : 1);
					for (int q = 0; q < pairs; ++q) {
						const double sg = o > 0 ? 1.0 : -1.0;
						const double oo = o + sg * (q * 3.0) - sg * 1.5;
						paint(dd, oo, dd + 22.5, oo, 1.8);
					}
				}
			}
			Designator(r, white);
		}
		const JVal& tp = D["tp"];
		for (size_t i = 0; i < tp.size(); ++i) yellow.Strip(tp[i][0].num(), tp[i][1].num(), tp[i][2].num(), tp[i][3].num(), 0.35, 0.08);
		// stand lead-in lines
		const JVal& sl = D["sl"];
		for (size_t s = 0; s < sl.size(); ++s)
			for (size_t i = 0; i + 3 < sl[s].size(); i += 2)
				yellow.Strip(sl[s][i].num(), sl[s][i + 1].num(), sl[s][i + 2].num(), sl[s][i + 3].num(), 0.3, 0.06);
	}

	// runway designator painted as strokes: letter nearest the threshold, number beyond it (9 m tall characters)
	void Designator(const Rw& r, MeshBuf& white) {
		static const double kSeg[][4] = {
			{0,0,1,0},{1,0,1,1},{1,1,0,1},{0,1,0,0},                         // 0: 0-3
			{0.5,0,0.5,1},                                                   // 1: 4
			{0,1,1,1},{1,1,1,0.5},{1,0.5,0,0.5},{0,0.5,0,0},{0,0,1,0},       // 2: 5-9
			{0,1,1,1},{1,1,1,0},{1,0,0,0},{0,0.5,1,0.5},                     // 3: 10-13
			{0,1,0,0.5},{0,0.5,1,0.5},{1,1,1,0},                             // 4: 14-16
			{1,1,0,1},{0,1,0,0.5},{0,0.5,1,0.5},{1,0.5,1,0},{1,0,0,0},       // 5: 17-21
			{1,1,0,1},{0,1,0,0},{0,0,1,0},{1,0,1,0.5},{1,0.5,0,0.5},         // 6: 22-26
			{0,1,1,1},{1,1,1,0},                                             // 7: 27-28
			{0,0,1,0},{1,0,1,1},{1,1,0,1},{0,1,0,0},{0,0.5,1,0.5},           // 8: 29-33
			{1,0,1,1},{1,1,0,1},{0,1,0,0.5},{0,0.5,1,0.5},{1,0,0,0},         // 9: 34-38
			{0,1,0,0},{0,0,1,0},                                             // L: 39-40
			{0,0,0,1},{0,1,1,1},{1,1,1,0.5},{1,0.5,0,0.5},{0.35,0.5,1,0},    // R: 41-45
			{1,1,0,1},{0,1,0,0},{0,0,1,0},                                   // C: 46-48
		};
		auto range = [](char ch, int& a, int& b) {
			switch (ch) {
			case '0': a = 0; b = 4; return; case '1': a = 4; b = 5; return; case '2': a = 5; b = 10; return;
			case '3': a = 10; b = 14; return; case '4': a = 14; b = 17; return; case '5': a = 17; b = 22; return;
			case '6': a = 22; b = 27; return; case '7': a = 27; b = 29; return; case '8': a = 29; b = 34; return;
			case '9': a = 34; b = 39; return; case 'L': a = 39; b = 41; return; case 'R': a = 41; b = 46; return;
			case 'C': a = 46; b = 49; return; default: a = b = 0; return;
			}
		};
		const V2 fwd(r.ux, r.uy), right(r.uy, -r.ux);
		const V2 thr(r.x, r.y);
		const double cw = 3.0, chh = 9.0, gap = 1.6, sw = 0.9;
		auto line = [&](const std::string& txt, double d0) {
			const double nch = (double)txt.size();
			const double total = nch * cw + (nch > 1.0 ? (nch - 1.0) * gap : 0.0);
			for (size_t i = 0; i < txt.size(); ++i) {
				int a, b;
				range(txt[i], a, b);
				const double x0 = -total * 0.5 + (double)i * (cw + gap);
				for (int s = a; s < b; ++s) {
					V2 p0 = thr + right * (x0 + kSeg[s][0] * cw) + fwd * (d0 + kSeg[s][1] * chh);
					V2 p1 = thr + right * (x0 + kSeg[s][2] * cw) + fwd * (d0 + kSeg[s][3] * chh);
					const V2 dd = (p1 - p0).normalized() * (sw * 0.5);
					p0 = p0 - dd; p1 = p1 + dd;
					white.Strip(p0.x, p0.y, p1.x, p1.y, sw, 0.15);
				}
			}
		};
		std::string num, let;
		for (char ch : r.name) { if (ch >= '0' && ch <= '9') num += ch; else if (ch == 'L' || ch == 'R' || ch == 'C') let += ch; }
		double d = 66.0;
		if (!let.empty()) { line(let, d); d += chh + 6.0; }
		line(num, d);
	}

	void Lights() {
		auto add = [&](double r, double g, double b, const V2& p, double h) {
			S.lamps.push_back({(float)p.x, (float)p.y, (float)h, (float)r, (float)g, (float)b});
		};
		for (const Rw& r : rws) {
			const double L = r.len, hw = r.w / 2.0;
			auto at = [&](double d, double o) { return V2(r.x + r.ux * d - r.uy * o, r.y + r.uy * d + r.ux * o); };
			for (double o = -hw; o <= hw; o += 3.0) { add(0.1, 1.0, 0.35, at(0.0, o), 0.4); add(1.0, 0.12, 0.08, at(-3.0, o), 0.4); }
			if (!r.name.empty() && r.name[0] == '2') {
				for (double d = 0.0; d <= L; d += 30.0) {
					for (double oo : {-hw - 1.5, hw + 1.5}) add(1.0, 0.95, 0.8, at(d, oo), 0.4);
					if (d > L - 300.0) add(1.0, 0.25, 0.15, at(d, 0.0), 0.2); else add(1.0, 0.95, 0.85, at(d, 0.0), 0.2);
				}
			}
			for (double d2 = 30.0; d2 <= 900.0; d2 += 30.0) {
				for (double oo : {-6.0, -3.0, 0.0, 3.0, 6.0}) add(1.0, 0.95, 0.8, at(-d2, oo), 1.2);
				if (std::fabs(d2 - 300.0) < 1.0) for (int oo = -15; oo <= 15; oo += 3) add(1.0, 0.95, 0.8, at(-d2, oo), 1.2);
			}
			for (int i = 0; i < 4; ++i) { if (i < 2) add(1, 1, 1, at(400.0, -hw - 15.0 - i * 9.0), 0.9); else add(1, 0.1, 0.1, at(400.0, -hw - 15.0 - i * 9.0), 0.9); }
		}
		const JVal& tp = D["tp"];
		for (size_t i = 0; i < tp.size(); i += 2) {
			const double x0 = tp[i][0].num(), y0 = tp[i][1].num(), x1 = tp[i][2].num(), y1 = tp[i][3].num();
			add(0.1, 0.85, 0.3, V2((x0 + x1) / 2.0, (y0 + y1) / 2.0), 0.15);
			const double l = std::sqrt((x1 - x0) * (x1 - x0) + (y1 - y0) * (y1 - y0));
			if (l > 1.0) {
				const double ox = -(y1 - y0) / l * 12.5, oy = (x1 - x0) / l * 12.5;
				add(0.15, 0.3, 1.0, V2(x0 + ox, y0 + oy), 0.4);
				add(0.15, 0.3, 1.0, V2(x0 - ox, y0 - oy), 0.4);
			}
		}
	}

	void Tower() {
		const V3 c = MV(ap.towerX, ap.towerY, 0);
		const double hk = ap.eye / 71.0;
		MeshBuf& t = S.mesh[MK_Tower];
		t.color = Col(0.9, 0.9, 0.88);
		t.Lathe(c, {V2(0, 7.5), V2(58, 5.2), V2(63, 7.5), V2(66, 10.8), V2(67, 10.8)}, 28, hk);
		MeshBuf& g = S.mesh[MK_TowerGlass];
		g.color = Col(0.16, 0.24, 0.30);
		g.Lathe(c + V3(0, 0, 67 * hk), {V2(0, 10.8), V2(5.5, 12.4), V2(6.0, 11.2)}, 20, 1.0);
		t.color = Col(0.85, 0.85, 0.85);
		t.Lathe(c + V3(0, 0, 73 * hk), {V2(0, 12.8), V2(1.2, 12.8), V2(2.0, 4.0), V2(2.1, 0.01)}, 20, 1.0);
		t.color = Col(0.8, 0.1, 0.1);
		t.Cyl(c + V3(0, 0, 75 * hk), c + V3(0, 0, 88 * hk), 0.25, 6);
	}

	void Masts() {
		MeshBuf& m = S.mesh[MK_Mast];
		MeshBuf& h = S.mesh[MK_FloodHead];
		m.color = Col(0.6, 0.62, 0.64);
		h.color = Col(0.2, 0.2, 0.2);
		const JVal& st = D["st"];
		for (size_t i = 1; i <= st.size(); ++i) {
			if (i % 7 != 0) continue;
			const V2 p(st[i - 1][0].num() + 26.0, st[i - 1][1].num() + 14.0);
			m.Cyl(MV(p.x, p.y, 0), MV(p.x, p.y, 30), 0.45, 6);
			h.Box(p, 30.0, 5.0, 2.2, 1.2, V2(1, 0));
			if (i % 14 == 0) S.floods.push_back({p.x, p.y, 30.0});
		}
	}

	void Grass() {
		MeshBuf& g = S.mesh[MK_Grass];
		g.color = Col(1, 1, 1);
		const double x0 = S.fx0, y0 = S.fy0, x1 = S.fx1, y1 = S.fy1;
		// platform in 500 m tiles (keeps triangles small for lighting), with a skirt down to the terrain
		const int nx = std::max(1, (int)((x1 - x0) / 500.0)), ny = std::max(1, (int)((y1 - y0) / 500.0));
		for (int j = 0; j < ny; ++j)
			for (int i = 0; i < nx; ++i) {
				const double ax = Lerpd(x0, x1, (double)i / nx), bx = Lerpd(x0, x1, (double)(i + 1) / nx);
				const double ay = Lerpd(y0, y1, (double)j / ny), by = Lerpd(y0, y1, (double)(j + 1) / ny);
				g.Quad(MV(ax, ay, -0.05), MV(bx, ay, -0.05), MV(bx, by, -0.05), MV(ax, by, -0.05), kUp);
			}
		const V3 c[4] = {MV(x0, y0, -0.05), MV(x1, y0, -0.05), MV(x1, y1, -0.05), MV(x0, y1, -0.05)};
		for (int i = 0; i < 4; ++i) {
			const V3 a = c[i], b = c[(i + 1) % 4];
			const V3 out = V3(b.y - a.y, -(b.x - a.x), 0).normalized();
			g.Quad(a, b, b + V3(0, 0, -40), a + V3(0, 0, -40), out);
		}
	}
};

} // namespace

bool BuildAirport(const AirportInfo& ap, const JVal& D, const JVal* bld, AirportScene& S) {
	if (D.kind != JVal::Obj) return false;
	Builder B(ap, D, S);
	B.towerXY = V2(ap.towerX, ap.towerY);
	B.uk = std::string(ap.code) == "LHR";
	// terminal centre
	V2 c;
	int n = 0;
	const JVal& tm = D["tm"];
	for (size_t i = 0; i < tm.size(); ++i)
		for (size_t k = 0; k + 1 < tm[i].size(); k += 2) { c = c + V2(tm[i][k].num(), tm[i][k + 1].num()); ++n; }
	S.center = n > 0 ? c * (1.0 / n) : V2();
	// runways (both directions)
	const JVal& rw = D["rw"];
	double mnx = S.center.x, mny = S.center.y, mxx = S.center.x, mxy = S.center.y;
	auto grow = [&](double x, double y) { mnx = std::min(mnx, x); mny = std::min(mny, y); mxx = std::max(mxx, x); mxy = std::max(mxy, y); };
	for (size_t i = 0; i < rw.size(); ++i) {
		const JVal& r = rw[i];
		const double ax = r["a"][0].num(), ay = r["a"][1].num(), bx = r["b"][0].num(), by = r["b"][1].num();
		const double l = std::sqrt((ax - bx) * (ax - bx) + (ay - by) * (ay - by));
		if (l < 1.0) continue;
		B.rws.push_back({r["n2"].str(), bx, by, (ax - bx) / l, (ay - by) / l, l, r["w"].num(45.0)});
		B.rws.push_back({r["n1"].str(), ax, ay, (bx - ax) / l, (by - ay) / l, l, r["w"].num(45.0)});
		grow(ax, ay); grow(bx, by);
	}
	const JVal& aps = D["ap"];
	for (size_t i = 0; i < aps.size(); ++i)
		for (size_t k = 0; k + 1 < aps[i].size(); k += 2) grow(aps[i][k].num(), aps[i][k + 1].num());
	S.fx0 = mnx - 350.0; S.fy0 = mny - 350.0; S.fx1 = mxx + 350.0; S.fy1 = mxy + 350.0;

	B.Grass();
	B.Surfaces();
	B.Markings();
	B.Lights();
	if (bld && bld->kind == JVal::Obj && (*bld)["b"].size() > 0) {
		const JVal& bs = (*bld)["b"];
		for (size_t i = 0; i < bs.size(); ++i) if (bs[i]["c"].str() == "terminal") B.terminals.push_back(Pts(bs[i]["p"]));
		for (size_t i = 0; i < bs.size(); ++i) B.Building(bs[i]);
		B.JetBridges((*bld)["jb"]);
	} else {
		// fallback: simple extruded buildings and terminals from the layout file
		Rng r(5);
		const JVal& bd = D["bd"];
		for (size_t i = 0; i < bd.size(); ++i) {
			const std::vector<V2> p = Pts(bd[i]);
			if (p.size() < 3) continue;
			const double h = r.range(9.0, 18.0);
			B.walls.color = Col(0.8, 0.8, 0.78, r.f()); B.walls.u2x = 3; B.walls.u2y = 3;
			B.Ring(p, 0, h, B.walls);
			B.roofs.color = Col(0.5, 0.5, 0.5); B.roofs.u2x = 0;
			B.Fill(p, {}, h, B.roofs);
		}
		for (size_t i = 0; i < tm.size(); ++i) {
			const std::vector<V2> p = Pts(tm[i]);
			if (p.size() < 3) continue;
			B.terminals.push_back(p);
			B.walls.color = Col(0.82, 0.84, 0.86, 0.3); B.walls.u2x = 2; B.walls.u2y = 5;
			B.Ring(p, 0, 24, B.walls);
			B.TerminalRoof(p, {}, 24, std::fabs(PolyArea(p)));
		}
		B.JetBridges(JVal());
	}
	B.Tower();
	B.Masts();
	return true;
}

} // namespace atc

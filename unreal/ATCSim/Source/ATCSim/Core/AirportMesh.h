// Hand-built airport scenery from the airport data (runways, aprons, taxiways, stands) and the OpenStreetMap buildings
// (footprints, heights, storeys, roof shapes): pavement, markings, lights, terminals with glass facades and jet bridges,
// hangars, car parks, offices, houses, canopies, tanks and the control tower. Plain C++, no engine types.
//
// Frame: metres, x east, y north, z up (right-handed). Triangles are wound counter-clockwise around their normal.
// Vertex data per buffer: position, normal, colour (linear RGB + per-building seed in alpha), uv1 (facade style and
// storey height for walls, covering kind for roofs).
#pragma once
#include "AtcCore.h"
#include "Json.h"
#include <cstdint>
#include <string>
#include <vector>

namespace atc {

struct V3 {
	double x = 0.0, y = 0.0, z = 0.0;
	V3() = default;
	V3(double X, double Y, double Z) : x(X), y(Y), z(Z) {}
	V3 operator+(const V3& o) const { return {x + o.x, y + o.y, z + o.z}; }
	V3 operator-(const V3& o) const { return {x - o.x, y - o.y, z - o.z}; }
	V3 operator*(double k) const { return {x * k, y * k, z * k}; }
	V3 operator-() const { return {-x, -y, -z}; }
	double dot(const V3& o) const { return x * o.x + y * o.y + z * o.z; }
	V3 cross(const V3& o) const { return {y * o.z - z * o.y, z * o.x - x * o.z, x * o.y - y * o.x}; }
	double length() const;
	V3 normalized() const;
};

struct RGBA {
	float r = 1.f, g = 1.f, b = 1.f, a = 1.f;
};

struct MeshBuf {
	std::vector<float> P;      // x y z
	std::vector<float> N;      // x y z
	std::vector<float> C;      // r g b a (linear)
	std::vector<float> U0;     // uv0: metres (walls: along / up, slopes: along eave / up slope, flat: x / y)
	std::vector<float> U2;     // uv1
	std::vector<uint32_t> I;
	RGBA color;                // current vertex colour
	float u2x = 0.f, u2y = 0.f;

	size_t Verts() const { return P.size() / 3; }
	size_t Tris() const { return I.size() / 3; }
	uint32_t Vert(const V3& p, const V3& n);
	// triangle facing n (flat normal)
	void Tri(const V3& a, const V3& b, const V3& c, const V3& n);
	// triangle with per-vertex normals, facing their mean
	void Tri3(const V3& a, const V3& b, const V3& c, const V3& na, const V3& nb, const V3& nc);
	void Quad(const V3& a, const V3& b, const V3& c, const V3& d, const V3& n);
	// box standing on z: centre c, "along" axis ax (unit), sizes along / across / height
	void Box(const V2& c, double z, double along, double across, double height, const V2& ax);
	void Cyl(const V3& a, const V3& b, double r, int segs, bool caps = true);
	// horizontal strip between two points
	void Strip(double x1, double y1, double x2, double y2, double w, double z);
	// surface of revolution around the vertical axis at c: profile points (height, radius)
	void Lathe(const V3& c, const std::vector<V2>& prof, int segs, double hscale);
};

enum MeshKind {
	MK_Grass,       // airfield grass platform
	MK_Concrete,    // aprons
	MK_Asphalt,     // taxiways, shoulders, stand lead-ins
	MK_Runway,      // runway surface
	MK_White,       // white paint
	MK_Yellow,      // yellow paint
	MK_Walls,       // building facades (procedural windows)
	MK_Roofs,       // roof coverings
	MK_Detail,      // fascias, parapets, plant, jet bridges, columns (vertex colour)
	MK_Glass,       // skylights, glass roofs
	MK_Tower,       // control tower shaft and roof
	MK_TowerGlass,  // tower cab glazing
	MK_Mast,        // floodlight masts
	MK_FloodHead,   // floodlight heads (glow at night)
	MK_Count
};

struct Lamp { float x, y, z, r, g, b; };
struct CarInst { float x, y, z, yaw, r, g, b; };     // yaw: radians, math angle of the car's length axis
struct RunwayLabel { std::string text; double x, y, yaw; };   // yaw: math angle (radians) of the reading direction
struct Flood { double x, y, z; };

struct AirportScene {
	MeshBuf mesh[MK_Count];
	std::vector<Lamp> lamps;
	std::vector<CarInst> cars;
	std::vector<RunwayLabel> labels;
	std::vector<Flood> floods;
	double fx0 = 0, fy0 = 0, fx1 = 0, fy1 = 0;   // airfield rectangle (grass platform)
	V2 center;                                   // centre of the terminal area
	size_t TotalTris() const;
};

// layout: the airport json (rw, ap, tp, tm, st, sl, ...); buildings: the *_bld.json (may be null)
bool BuildAirport(const AirportInfo& ap, const JVal& layout, const JVal* buildings, AirportScene& out);

// 2D geometry helpers (exposed for tests)
double PolyArea(const std::vector<V2>& p);
bool PointInPoly(const std::vector<V2>& p, const V2& q);
std::vector<uint32_t> Triangulate(const std::vector<V2>& p);           // CCW simple polygon
std::vector<V2> Keyhole(const std::vector<V2>& outer, std::vector<V2> hole);
std::vector<V2> ConvexHull(std::vector<V2> p);
std::vector<V2> OffsetPoly(const std::vector<V2>& p, double d);        // CCW in, d > 0 outward; empty if it collapses

} // namespace atc

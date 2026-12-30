// ATC simulation core: airports, airlines, ground/tower traffic and the center (radar) position.
// Plain C++17 (no engine types), so it can be built and tested without Unreal. Ported from the Godot version.
// Map frame: metres, x east, y north, origin = AirportInfo::originLat/Lon. Ground headings are math angles
// (radians, counter-clockwise from east); radar headings are compass degrees.
#pragma once
#include <functional>
#include <map>
#include <memory>
#include <random>
#include <set>
#include <string>
#include <vector>

namespace atc {

struct V2 {
	double x = 0.0, y = 0.0;
	V2() = default;
	V2(double X, double Y) : x(X), y(Y) {}
	V2 operator+(const V2& o) const { return {x + o.x, y + o.y}; }
	V2 operator-(const V2& o) const { return {x - o.x, y - o.y}; }
	V2 operator*(double k) const { return {x * k, y * k}; }
	bool operator==(const V2& o) const { return x == o.x && y == o.y; }
	double dot(const V2& o) const { return x * o.x + y * o.y; }
	double length() const;
	double dist(const V2& o) const { return (*this - o).length(); }
	double angle() const;
	V2 lerp(const V2& o, double t) const { return {x + (o.x - x) * t, y + (o.y - y) * t}; }
	V2 normalized() const;
};

struct AirlineInfo {
	const char* code;
	const char* tel;
	const char* narrow;   // comma separated ICAO types
	const char* wide;
	float r, g, b;        // tail colour
};

struct AirportInfo {
	const char* code;
	const char* icao;
	const char* name;
	const char* file;            // data file name, e.g. muc.json
	double originLat, originLon; // geographic position of the map origin (fitted to the real runways)
	double ellipsoidHeight;      // approximate ellipsoidal height of the field (m), refined at run time
	double lat, lon;             // airport reference point (sun position)
	int utc;
	std::vector<std::string> arr, dep;
	double towerX, towerY, eye;  // tower cab position on the map and eye height above ground
	const char* arp;
	const char* ent;
	const char* ex;
	const char* routes;
};

const AirportInfo* FindAirport(const std::string& code);
const std::vector<AirportInfo>& Airports();
const AirlineInfo* FindAirline(const std::string& code);
bool IsWide(const std::string& type);

struct Runway {
	std::string name;
	double x = 0, y = 0, ux = 0, uy = 0, len = 0, w = 0, tside = 1;
};

struct Stand {
	V2 p;
	double hdg = 0;    // compass degrees
	std::string name;
	bool busy = false;
};

// tower / ground flight
struct Flight {
	int id = 0;
	std::string cs, al, tel, num, typ, other, rw, st, ctl = "T";
	bool dep = false, clr = false, wide = false, held = false, nagged = false;
	double v = 0, d = 0, alt = 0, vs = 0, pitch = 0, s = 0, hdg = 0, timer = 0, airborne = 0, ask = 0;
	V2 pos;
	std::vector<V2> path;
	int stand = -1;
	// visual state
	bool gear = true, lights = false;
	int touchdowns = 0;     // increments at each touchdown (tyre smoke)
};

// radar flight (center)
struct RFlight {
	int id = 0;
	std::string cs, al, tel, num, typ, other, rw, dct, exit, ctl = "C", st;
	bool wide = false, dep = false, cleared = false, ils = false, twr = false, rc = false, orbit = false;
	bool conflict = false, passed = false, outbound = false;
	V2 pos;
	double alt = 0, hdg = 0, spd = 0, ta = 0, th = -1, ts = 0, called = 0, ask = 0;
	std::vector<V2> trail;
};

struct ParkedAircraft {
	V2 p;
	double hdg = 0;   // math angle, radians
	std::string al;
	bool wide = false;
};

class Sim {
public:
	// position: tower | ground | both | center | all ; traffic: 0 light, 1 normal, 2 busy
	bool Load(const std::string& airport, const std::string& jsonText, const std::string& position, int traffic, unsigned seed);
	void Step(double dt);
	// runs a typed transmission; selectedCs may be empty. Returns a message for the log (or "").
	std::string Exec(const std::string& text, const std::string& selectedCs);
	// one-click commands for the selected tower/ground flight
	std::string Command(const std::string& cs, const std::string& cmd);

	bool Local(const std::string& ctl) const;   // is this controller letter on the player's frequency?
	bool Mine(const std::string& ctl) const { return humans.count(ctl) > 0; }
	static std::string Spell(const std::string& s);
	static std::string RwySay(const std::string& n);
	static std::string CallSay(const std::string& tel, const std::string& num);
	static std::string Who(const std::string& cs, const std::string& ctl, const Sim& sim);
	static std::string AltSay(double ft, int ta);
	static double Course(const Runway& r);
	static double Bearing(const V2& a, const V2& b);

	Flight* FindFlight(const std::string& cs);
	RFlight* FindRadar(const std::string& cs);
	V2 HoldPoint(const std::string& rw) const;

	// public state (read by the renderer)
	const AirportInfo* ap = nullptr;
	std::string position = "tower";
	std::set<std::string> humans;
	std::map<std::string, Runway> RW;
	std::vector<Stand> stands;
	std::vector<std::unique_ptr<Flight>> P;
	std::vector<std::unique_ptr<RFlight>> C;
	std::vector<ParkedAircraft> parked;
	std::map<std::string, V2> fixes, ent, ex;
	V2 terminalCenter;
	int score = 0;
	int trafficLevel = 1;
	int transition = 5000;
	// statistics (tests)
	int landed = 0, departed = 0, stcaCount = 0, goArounds = 0;

	std::function<void(const std::string& cs, const std::string& msg, const std::string& ctl)> OnRadio;
	std::function<void()> OnChanged;

	// spawning (also used by tests)
	void SpawnArrival(double atD = -9000.0, bool cleared = false, const RFlight* from = nullptr);
	void SpawnDeparture(bool atHold = false);
	void CenterSpawnArrival(bool onDownwind = false);

private:
	struct Node { V2 p; std::vector<int> nb; };
	std::vector<Node> graph;
	std::vector<std::pair<std::string, std::string>> routes;   // [dest, airline]
	std::mt19937 rng;
	int nextId = 1;
	double tA = 4.0, tD = 10.0, trailT = 0.0;
	std::set<std::string> conflictPairs;
	std::map<std::string, double> lastConflict;
	double simTime = 0.0;

	double Rand(double a, double b);
	int RandInt(int a, int b);   // inclusive
	void Changed() { if (OnChanged) OnChanged(); }
	void Say(const std::string& cs, const std::string& msg, const std::string& ctl) { if (OnRadio) OnRadio(cs, msg, ctl); }
	void Scored(int p) { score += p; }

	// taxi network
	void BuildGraph(const struct JVal& tp);
	int Closest(const V2& p) const;
	std::vector<V2> Route(const V2& from, const V2& to) const;

	// tower / ground
	Flight* NewFlight(bool dep, const RFlight* from);
	std::string Cmd(Flight& f, const std::string& c, const std::string& role);
	bool RunwayBusy(const std::string& rw, const Flight* me) const;
	bool ArrivalClose(const std::string& rw) const;
	void BeginLineup(Flight& f);
	void StartTaxiOut(Flight& f);
	void StartTaxiIn(Flight& f);
	void Ai(Flight& f, double dt);
	void StepFlight(Flight& f, double dt);
	void Vacate(Flight& f);
	bool Advance(Flight& f, double ds);
	static V2 PointAt(const std::vector<V2>& path, double s);
	double Turniness(const Flight& f) const;
	bool Ahead(const Flight& f, const Flight& o) const;
	bool Blocked(const Flight& f) const;
	void PlaceRwy(Flight& f);
	void Remove(Flight* f);
	std::string ParseTower(const std::string& raw, Flight* selected, const std::string& role);

	// center
	void AddDeparture(const Flight& t);
	void AddMissed(const Flight& t);
	void CenterAi(RFlight& f);
	void Fly(RFlight& f, double dt);
	void Separation();
	void RemoveRadar(RFlight* f);
	std::string ParseCenter(const std::string& raw, RFlight* selected, const std::string& role);
	bool RoleHas(const std::string& role, const std::string& ctl) const;
};

// Sun direction (east, north, up unit vector) for a local hour at the airport; doy = day of year.
void SunDirection(const AirportInfo& ap, double localHour, int utcOffset, int dayOfYear, double out[3]);
// UTC offset incl. EU/UK summer time for a month/day
int UtcOffset(const AirportInfo& ap, int month, int day);

} // namespace atc
